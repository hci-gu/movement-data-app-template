package study

import (
	"database/sql"
	"errors"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tools/security"
)

// Temporary App Review login. New client secrets create new test users; retries
// reuse the same user. No BankID order or provider result is fabricated.
func (s *Service) testLogin(e *core.RequestEvent) error {
	var in struct {
		ClientSecret string `json:"clientSecret"`
	}
	if err := e.BindBody(&in); err != nil || !secretPattern.MatchString(in.ClientSecret) {
		return problem(400, "invalidRequest", "Starta en ny testinloggning.")
	}
	attempt := "test-login:" + hash(in.ClientSecret)
	var user, event *core.Record
	err := s.App.RunInTransaction(func(tx core.App) error {
		var err error
		event, err = tx.FindFirstRecordByData("authentications", "attemptId", attempt)
		if err == nil {
			user, err = tx.FindRecordById("users", event.GetString("user"))
			return err
		}
		if !errors.Is(err, sql.ErrNoRows) {
			return err
		}
		user, err = newRecord(tx, "users")
		if err != nil {
			return err
		}
		user.Set("testLogin", true)
		user.SetPassword(randomSecret())
		if err = tx.Save(user); err != nil {
			return err
		}
		event, err = newRecord(tx, "authentications")
		if err != nil {
			return err
		}
		event.Set("attemptId", attempt)
		event.Set("user", user.Id)
		event.Set("purpose", "participant")
		event.Set("outcome", "accepted")
		event.Set("reason", "testLogin")
		event.Set("startedAt", s.now().Unix())
		event.Set("receivedAt", s.now().Unix())
		if err = tx.Save(event); err != nil {
			return err
		}
		cipher, err := s.Config.Seal("authentication:"+event.Id, AuthenticationEvidence{
			Provider: "testLogin", ReceivedAt: s.now().UTC().Format(time.RFC3339Nano),
			TestLogin: &TestLoginEvidence{ParticipantID: user.Id, TokenKeyHash: hash(user.TokenKey())},
		})
		if err != nil {
			return err
		}
		event.Set("evidenceCipher", cipher)
		return tx.Save(event)
	})
	if err != nil {
		return err
	}
	expires := time.Unix(int64(event.GetInt("receivedAt")), 0).Add(SessionLifetime)
	if !expires.After(s.now()) || !s.validAuthentication(s.App, event.Id, "participant", "", user.Id) {
		return problem(401, "sessionExpired", "Starta en ny testinloggning.")
	}
	token, err := security.NewJWT(jwt.MapClaims{
		core.TokenClaimType: core.TokenTypeAuth, core.TokenClaimId: user.Id,
		core.TokenClaimCollectionId: user.Collection().Id, core.TokenClaimRefreshable: false,
		"authentication": event.Id, "exp": expires.Unix(),
	}, user.TokenKey()+user.Collection().AuthToken.Secret, expires.Sub(s.now()))
	if err != nil {
		return err
	}
	return e.JSON(200, grant{Token: token, ExpiresAt: expires.Unix(), Record: s.userDTO(user)})
}

type TestLoginEvidence struct {
	ParticipantID string `json:"participantId"`
	TokenKeyHash  string `json:"tokenKeyHash"`
}
