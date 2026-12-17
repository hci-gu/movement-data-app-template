package study

import (
	"context"
	"database/sql"
	"errors"
	"strings"
	"time"

	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tools/router"
)

// Only the originating app holds the enrollment secret. Each browser link
// authorizes one expected guardian and cannot be exchanged for a session.
type childEnrollment struct {
	child, userID, tokenKey string
	doc                     Document
	returning               bool
	expires                 time.Time
	guardians               []*enrollmentGuardian
}
type enrollmentGuardian struct {
	id, personal, authentication string
	enrollment                   *childEnrollment
}

func normalizeNumber(value string) string {
	value = strings.TrimSpace(value)
	if len(value) == 13 && value[8] == '-' {
		return value[:8] + value[9:]
	}
	return value
}

// The child does not have a BankID result to catch a transcription error.
func validEnrollmentNumber(number string, now time.Time) bool {
	return validIdentity(number, now) && (atLeastAge(number, now, 15) || int(number[11]-'0') == personalCheckDigit(number[:11]))
}

func withdrawalID(app core.App, userID string) (string, error) {
	// More than one withdrawal can occur for the same document.
	rows, err := app.FindRecordsByFilter("consent_acceptances", "user={:user} && withdrawnAt>0", "-withdrawnAt,-created,-id", 1, 0, dbx.Params{"user": userID})
	if err != nil {
		return "", err
	}
	if len(rows) == 0 {
		return "", nil
	}
	return rows[0].Id, nil
}

func (s *Service) currentGuardianDecision(app core.App, request *core.Record, version string) bool {
	userID := request.GetString("user")
	epoch, err := withdrawalID(app, userID)
	if err != nil {
		return false
	}
	rows, err := app.FindRecordsByFilter("guardian_decisions", "request={:r} && version={:v} && withdrawal={:w}", "-created,-id", 1, 0, dbx.Params{"r": request.Id, "v": version, "w": epoch})
	if err != nil || len(rows) == 0 {
		return false
	}
	row := rows[0]
	doc, err := app.FindRecordById("consent_texts", version)
	var ev ConsentEvidence
	return err == nil && s.Config.Open("decision:"+row.Id, row.GetString("evidenceCipher"), &ev) == nil &&
		ev.Method == "guardianWebApproval" && ev.ParticipantID == userID && ev.GuardianRequestID == request.Id &&
		ev.WithdrawalID == epoch && ev.Document == documentDTO(doc) && ev.PersonalNumber == request.GetString("personalNumber") &&
		ev.AuthenticationID == row.GetString("authentication") && s.validAuthentication(app, ev.AuthenticationID, "guardian", ev.PersonalNumber, userID)
}

func (s *Service) validParticipantEvent(app core.App, user *core.Record, auth string) bool {
	if s.validAuthentication(app, auth, "participant", user.GetString("personalNumber"), user.Id) {
		return true
	}
	event, err := app.FindRecordById("authentications", auth)
	if err != nil || event.GetString("purpose") != "guardian" {
		return false
	}
	var ev AuthenticationEvidence
	if s.Config.Open("authentication:"+auth, event.GetString("evidenceCipher"), &ev) != nil || ev.Child != user.GetString("personalNumber") {
		return false
	}
	requests, err := s.guardianRequests(app, user.Id)
	if err != nil {
		return false
	}
	for _, r := range requests {
		if s.validAuthentication(app, auth, "guardian", r.GetString("personalNumber"), user.Id) {
			return true
		}
	}
	return false
}

func (s *Service) invitation(id string) *enrollmentGuardian {
	s.enrollmentMu.Lock()
	defer s.enrollmentMu.Unlock()
	g := s.invitations[id]
	if g == nil || !s.now().Before(g.enrollment.expires) {
		return nil
	}
	return g
}

func (s *Service) startInvitedGuardian(ctx context.Context, g *enrollmentGuardian, ip string) (*Attempt, string, error) {
	s.startMu.Lock()
	defer s.startMu.Unlock()
	secret := randomSecret()
	a := &Attempt{ID: attemptID(secret), SecretHash: hash(secret), Purpose: "guardian", Mode: "qr", ExpectedGuardian: g.personal, GuardianRequestID: g.id, Invitation: g, IP: ip, Nonce: randomSecret(), Status: "pending", StartedAt: s.now(), ExpiresAt: s.now().Add(AttemptLifetime)}
	a, err := s.startOrder(ctx, a)
	if err != nil {
		return nil, "", err
	}
	return a, a.ID + "." + secret, nil
}

type childInput struct {
	PersonalNumber string   `json:"personalNumber"`
	Guardians      []string `json:"guardians"`
	Returning      bool     `json:"returning"`
}

func (s *Service) registerEnrollment(g *router.RouterGroup[*core.RequestEvent]) {
	g.POST("/enrollment/route", func(e *core.RequestEvent) error {
		var in childInput
		if err := e.BindBody(&in); err != nil {
			return err
		}
		child := normalizeNumber(in.PersonalNumber)
		if !validEnrollmentNumber(child, s.now()) {
			return problem(400, "invalidIdentity", "Kontrollera personnumret och födelsedatumet.")
		}
		return e.JSON(200, map[string]bool{"guardianRequired": !atLeastAge(child, s.now(), 15)})
	})
	g.POST("/enrollment/guardians", func(e *core.RequestEvent) error {
		var in childInput
		if err := e.BindBody(&in); err != nil {
			return err
		}
		secret, en, err := s.beginEnrollment(in)
		if err != nil {
			return err
		}
		links := []string{}
		for _, guardian := range en.guardians {
			links = append(links, s.Config.PublicURL+"/guardian/"+guardian.id)
		}
		return e.JSON(201, map[string]any{"credential": secret, "links": links})
	})
	g.GET("/enrollment/session", func(e *core.RequestEvent) error {
		s.enrollmentMu.Lock()
		defer s.enrollmentMu.Unlock()
		en := s.enrollments[hash(bearer(e))]
		if en == nil || !s.now().Before(en.expires) {
			return restartRequired()
		}
		for _, g := range en.guardians {
			if g.authentication == "" {
				return e.JSON(200, map[string]bool{"pending": true})
			}
		}
		user, err := s.App.FindRecordById("users", en.userID)
		if err != nil {
			return err
		}
		doc, err := currentDocument(s.App)
		if err != nil || documentDTO(doc) != en.doc || user.TokenKey() != en.tokenKey || s.canConsentIndependently(user) || !s.guardianEligible(s.App, user) || en.returning && !s.activeConsent(s.App, user) {
			return restartRequired()
		}
		event, err := s.App.FindRecordById("authentications", en.guardians[0].authentication)
		if err != nil || !s.validParticipantEvent(s.App, user, event.Id) {
			return restartRequired()
		}
		expires := time.Unix(int64(event.GetInt("receivedAt")), 0).Add(SessionLifetime)
		token, err := s.sessionToken(user, event.Id, expires)
		if err != nil {
			return err
		}
		return e.JSON(200, map[string]any{"grant": grant{Token: token, ExpiresAt: expires.Unix(), Record: s.userDTO(user)}})
	})
}

func (s *Service) beginEnrollment(in childInput) (string, *childEnrollment, error) {
	child := normalizeNumber(in.PersonalNumber)
	if !validEnrollmentNumber(child, s.now()) || atLeastAge(child, s.now(), 15) || len(in.Guardians) < 1 || len(in.Guardians) > 2 || in.Returning && len(in.Guardians) != 1 {
		return "", nil, problem(400, "invalidEnrollment", "Kontrollera deltagarens och vårdnadshavarnas uppgifter.")
	}
	if s.Config.PublicURL == "" {
		return "", nil, problem(503, "publicURLMissing", "Länkar till vårdnadshavare är inte konfigurerade.")
	}
	doc, err := currentDocument(s.App)
	if err != nil {
		return "", nil, err
	}
	en := &childEnrollment{child: child, returning: in.Returning, doc: documentDTO(doc), expires: s.now().Add(30 * time.Minute)}
	for _, p := range in.Guardians {
		p = normalizeNumber(p)
		if !adult(p, s.now()) || len(en.guardians) > 0 && p == en.guardians[0].personal {
			return "", nil, problem(400, "invalidGuardian", "Ange ett eget personnummer för varje myndig vårdnadshavare.")
		}
		en.guardians = append(en.guardians, &enrollmentGuardian{id: randomSecret(), personal: p, enrollment: en})
	}
	s.enrollmentMu.Lock()
	defer s.enrollmentMu.Unlock()
	if s.enrollments == nil {
		s.enrollments = map[string]*childEnrollment{}
		s.invitations = map[string]*enrollmentGuardian{}
	}
	for key, old := range s.enrollments {
		if !s.now().Before(old.expires) {
			delete(s.enrollments, key)
			for _, g := range old.guardians {
				delete(s.invitations, g.id)
			}
		}
	}
	if len(s.enrollments) >= MaxAttempts {
		return "", nil, problem(503, "busy", "Försök igen senare.")
	}
	secret := randomSecret()
	s.enrollments[hash(secret)] = en
	for _, g := range en.guardians {
		s.invitations[g.id] = g
	}
	return secret, en, nil
}

func (s *Service) confirmInvitation(a *Attempt, in AcceptanceInput) error {
	s.enrollmentMu.Lock()
	defer s.enrollmentMu.Unlock()
	g := a.Invitation
	en := g.enrollment
	if !s.now().Before(en.expires) || a.Status != "accepted" || !s.alive(a) || a.PersonalNumber != g.personal {
		return restartRequired()
	}
	if g.authentication != "" {
		return nil
	}
	var userID, key string
	err := s.App.RunInTransaction(func(tx core.App) error {
		doc, err := currentDocument(tx)
		if err != nil || documentDTO(doc) != en.doc || !en.returning && (in.Version != doc.Id || in.DocumentHash != en.doc.DocumentHash) {
			return restartRequired()
		}
		user, err := tx.FindFirstRecordByFilter("users", "personalNumber={:p} && mappingRevision=''", dbx.Params{"p": en.child})
		mismatch := problem(403, "guardianMismatch", "Kontrollera personnumren och om deltagaren redan är registrerad.")
		if errors.Is(err, sql.ErrNoRows) && !en.returning {
			user, err = newRecord(tx, "users")
			if err != nil {
				return err
			}
			user.Set("personalNumber", en.child)
			user.Set("guardianCount", len(en.guardians))
			user.SetPassword(randomSecret())
			if err = tx.Save(user); err != nil {
				return err
			}
			for i, guardian := range en.guardians {
				r, err := newRecord(tx, "guardian_requests")
				if err != nil {
					return err
				}
				id, err := generateGuardianRequestID(tx)
				if err != nil {
					return err
				}
				r.Id = id
				r.Set("user", user.Id)
				r.Set("personalNumber", guardian.personal)
				r.Set("slot", i+1)
				if err = tx.Save(r); err != nil {
					return err
				}
			}
		} else if errors.Is(err, sql.ErrNoRows) {
			return mismatch
		} else if err != nil {
			return err
		}
		if s.canConsentIndependently(user) {
			return mismatch
		}
		if en.userID != "" && (user.Id != en.userID || user.TokenKey() != en.tokenKey) {
			return restartRequired()
		}
		requests, err := s.guardianRequests(tx, user.Id)
		if err != nil {
			return err
		}
		roster := map[string]*core.Record{}
		for _, r := range requests {
			roster[r.GetString("personalNumber")] = r
		}
		if !en.returning && (len(roster) != len(en.guardians) || len(roster) != user.GetInt("guardianCount")) {
			return mismatch
		}
		for _, guardian := range en.guardians {
			if roster[guardian.personal] == nil {
				return mismatch
			}
		}
		if en.returning && (!s.activeConsent(tx, user) || !s.guardianEligible(tx, user)) {
			return mismatch
		}
		event, err := tx.FindRecordById("authentications", a.AuthenticationID)
		if err != nil {
			return err
		}
		event.Set("user", user.Id)
		if err = tx.Save(event); err != nil {
			return err
		}
		if !s.validParticipantEvent(tx, user, event.Id) {
			return mismatch
		}
		if !en.returning {
			epoch, err := withdrawalID(tx, user.Id)
			if err != nil {
				return err
			}
			r, err := newRecord(tx, "guardian_decisions")
			if err != nil {
				return err
			}
			r.Set("request", roster[g.personal].Id)
			r.Set("version", doc.Id)
			r.Set("withdrawal", epoch)
			r.Set("authentication", event.Id)
			r.Id = core.GenerateDefaultRandomId()
			ev := ConsentEvidence{Method: "guardianWebApproval", Document: en.doc, AuthenticationID: event.Id, PersonalNumber: g.personal, ParticipantID: user.Id, GuardianRequestID: roster[g.personal].Id, WithdrawalID: epoch, AcceptedAt: s.now().Unix()}
			cipher, err := s.Config.Seal("decision:"+r.Id, ev)
			if err != nil {
				return err
			}
			r.Set("evidenceCipher", cipher)
			if err = tx.Save(r); err != nil {
				return err
			}
		}
		userID, key = user.Id, user.TokenKey()
		return nil
	})
	if err == nil {
		en.userID, en.tokenKey, g.authentication = userID, key, a.AuthenticationID
	}
	return err
}
