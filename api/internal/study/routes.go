package study

import (
	"app/internal/questionnaires"
	"crypto/subtle"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/pocketbase/dbx"
	validation "github.com/pocketbase/ozzo-validation/v4"
	"github.com/pocketbase/pocketbase/apis"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tools/router"
	"github.com/pocketbase/pocketbase/tools/security"
)

func problem(status int, reason, message string) error {
	return apis.NewApiError(status, message, map[string]any{"reason": validation.NewError(reason, message)})
}
func restartRequired() error {
	return problem(410, "attemptExpired", "This BankID request has expired or the server restarted. Start a new request.")
}
func bearer(e *core.RequestEvent) string {
	return strings.TrimPrefix(e.Request.Header.Get("Authorization"), "Bearer ")
}
func splitCredential(value string) (string, string, bool) {
	id, secret, ok := strings.Cut(value, ".")
	return id, secret, ok && len(id) == 32 && secretPattern.MatchString(secret)
}

type rateEntry struct {
	count int
	reset time.Time
}

func (s *Service) throttle(e *core.RequestEvent) error {
	e.Response.Header().Set("Cache-Control", "no-store")
	e.Response.Header().Set("Referrer-Policy", "no-referrer")
	ip, err := s.Config.endUserIP(e.Request)
	if err != nil {
		return problem(400, "invalidIP", "Unable to establish your connection.")
	}
	s.rateMu.Lock()

	guardianLink := e.Request.Method == http.MethodGet && strings.HasPrefix(e.Request.URL.Path, "/guardian/")
	category := "api"
	if guardianLink {
		category = "guardian-link"
		if strings.HasSuffix(e.Request.URL.Path, "/state") || strings.HasSuffix(e.Request.URL.Path, "/qr") {
			category = "guardian-poll"
		}
	}
	key := hash(ip + ":" + e.Request.Method + ":" + category)
	now := s.now()
	if len(s.rates) > 2048 {
		for k, v := range s.rates {
			if !now.Before(v.reset) {
				delete(s.rates, k)
			}
		}
	}
	v, ok := s.rates[key]
	if !ok && len(s.rates) >= 4096 {
		s.rateMu.Unlock()
		return problem(429, "rateLimited", "Please wait and try again.")
	}
	if !now.Before(v.reset) {
		v = rateEntry{reset: now.Add(time.Minute)}
	}
	v.count++
	s.rates[key] = v
	s.rateMu.Unlock()
	limit := 240 // Status plus animated QR image are polled once per second.
	if e.Request.Method == http.MethodPost {
		limit = 20
	}
	if guardianLink {
		limit = 10
		if strings.HasSuffix(e.Request.URL.Path, "/state") || strings.HasSuffix(e.Request.URL.Path, "/qr") {
			limit = 180
		}
	}
	if v.count > limit {
		e.Response.Header().Set("Retry-After", "60")
		return problem(429, "rateLimited", "Please wait and try again.")
	}
	return e.Next()
}

func (s *Service) RegisterRoutes(r *router.Router[*core.RequestEvent]) {
	s.registerLinks(r)
	s.registerQuestionnaireAccess()
	g := r.Group("/api")
	g.BindFunc(s.throttle)
	g.BindFunc(func(e *core.RequestEvent) error {
		e.Request.Body = http.MaxBytesReader(e.Response, e.Request.Body, 16384)
		return e.Next()
	})
	s.registerGuardianRoutes(r, g)
	s.registerEnrollment(g)
	// Temporary App Review entry point; uses the same session and consent routes.
	g.POST("/test-login", s.testLogin)
	g.GET("/movement/window", func(e *core.RequestEvent) error {
		date, err := questionnaires.TreatmentDate(s.App, e.Auth.Id, s.now())
		if err != nil {
			return problem(409, "treatmentRequired", "Svara på frågorna om behandling och behandlingsdatum innan du hämtar rörelsedata.")
		}
		from, to := questionnaires.MovementWindow(date, s.now())
		return e.JSON(200, map[string]any{"from": from.Format(time.RFC3339Nano), "to": to.Format(time.RFC3339Nano), "treatmentDate": date.Format("2006-01-02")})
	}).BindFunc(s.RequireSession, s.RequireConsent)

	g.GET("/consent/current", func(e *core.RequestEvent) error {
		doc, err := currentDocument(s.App)
		if err != nil {
			return problem(503, "consentUnavailable", "Study consent is not available yet.")
		}
		return e.JSON(200, map[string]any{"document": documentDTO(doc)})
	}).BindFunc(s.RequireSession)
	g.POST("/consent/accept", func(e *core.RequestEvent) error {
		var in AcceptanceInput
		if err := e.BindBody(&in); err != nil {
			return err
		}
		claims, err := security.ParseUnverifiedJWT(bearer(e))
		if err != nil {
			return err
		}
		authentication, _ := claims["authentication"].(string)
		if _, err := s.acceptConsent(e.Auth, authentication, in); err != nil {
			return err
		}
		return e.JSON(200, s.userDTO(e.Auth))
	}).BindFunc(s.RequireSession)
	g.POST("/bankid/attempts", func(e *core.RequestEvent) error {
		var in StartInput
		if err := e.BindBody(&in); err != nil {
			return problem(400, "invalidRequest", "Invalid request.")
		}
		in.PersonalNumber = normalizeNumber(in.PersonalNumber)
		if !validIdentity(in.PersonalNumber, s.now()) || !atLeastAge(in.PersonalNumber, s.now(), 15) {
			return problem(400, "invalidParticipant", "Ange deltagarens personnummer. Barn under 15 år behöver vårdnadshavare.")
		}
		ip, err := s.Config.endUserIP(e.Request)
		if err != nil {
			return err
		}
		a, err := s.Start(e.Request.Context(), in, ip)
		if err != nil {
			return err
		}
		a.mu.Lock()
		defer a.mu.Unlock()
		return s.attemptResponse(e, a)
	})
	g.GET("/bankid/attempts/{id}", s.withAttempt(s.attemptResponse))
	g.GET("/bankid/attempts/{id}/qr", s.withAttempt(func(e *core.RequestEvent, a *Attempt) error {
		value, err := s.qrImage(e.Request.Context(), a)
		if err != nil {
			return err
		}
		return e.JSON(200, map[string]string{"image": value})
	}))
	g.POST("/bankid/attempts/{id}/cancel", s.withAttempt(func(e *core.RequestEvent, a *Attempt) error {
		if err := s.cancel(e.Request.Context(), a); err != nil {
			return err
		}
		return s.attemptResponse(e, a)
	}))
	g.POST("/bankid/attempts/{id}/return", s.withAttempt(func(e *core.RequestEvent, a *Attempt) error {
		var in struct {
			Nonce string `json:"nonce"`
		}
		if err := e.BindBody(&in); err != nil {
			return err
		}
		if a.Mode != "sameDevice" || subtle.ConstantTimeCompare([]byte(in.Nonce), []byte(a.Nonce)) != 1 {
			return problem(400, "invalidReturn", "This BankID return does not match your request.")
		}
		return s.attemptResponse(e, a)
	}))
	g.GET("/me", func(e *core.RequestEvent) error { return e.JSON(200, s.userDTO(e.Auth)) }).BindFunc(s.RequireSession)
	g.POST("/logout", func(e *core.RequestEvent) error {
		e.Auth.RefreshTokenKey()
		if err := s.App.Save(e.Auth); err != nil {
			return err
		}
		return e.NoContent(204)
	}).BindFunc(s.RequireSession)
	g.POST("/consent/withdraw", func(e *core.RequestEvent) error {
		err := s.App.RunInTransaction(func(tx core.App) error {
			user, err := tx.FindRecordById("users", e.Auth.Id)
			if err != nil {
				return err
			}
			acceptances, err := tx.FindRecordsByFilter("consent_acceptances", "user={:user} && withdrawnAt=0", "", 0, 0, dbx.Params{"user": user.Id})
			if err != nil {
				return err
			}
			for _, acceptance := range acceptances {
				acceptance.Set("withdrawnAt", s.now().Unix())
				if err := tx.Save(acceptance); err != nil {
					return err
				}
			}
			user.RefreshTokenKey()
			return tx.Save(user)
		})
		if err != nil {
			return err
		}
		return e.NoContent(204)
	}).BindFunc(s.RequireSession)
	g.GET("/consent/receipt", func(e *core.RequestEvent) error {
		sig, err := s.activeAcceptance(s.App, e.Auth)
		if err != nil {
			sig, err = latestConsent(s.App, e.Auth.Id)
		}
		if err != nil || sig.GetString("user") != e.Auth.Id {
			return problem(404, "receiptUnavailable", "No consent receipt is available.")
		}
		var evidence ConsentEvidence
		if s.Config.Open("consent:"+sig.Id, sig.GetString("evidenceCipher"), &evidence) != nil || evidence.Method != "inAppAcceptance" || evidence.ParticipantID != e.Auth.Id || evidence.Document.ID != sig.GetString("version") || evidence.AcceptedAt != int64(sig.GetInt("acceptedAt")) {
			return problem(503, "receiptUnavailable", "The consent receipt could not be verified.")
		}
		status := "accepted"
		if sig.GetInt("withdrawnAt") != 0 {
			status = "withdrawn"
		}
		return e.JSON(200, map[string]any{"acceptanceId": sig.Id, "acceptedAt": sig.GetInt("acceptedAt"), "status": status, "document": evidence.Document})
	}).BindFunc(s.RequireSession)
}
func (s *Service) withAttempt(next func(*core.RequestEvent, *Attempt) error) func(*core.RequestEvent) error {
	return func(e *core.RequestEvent) error {
		a, err := s.owned(bearer(e))
		if err != nil {
			return err
		}
		a.mu.Lock()
		defer a.mu.Unlock()
		if a.ID != e.Request.PathValue("id") || !s.alive(a) {
			return restartRequired()
		}
		if a.Mode == "sameDevice" {
			ip, err := s.Config.endUserIP(e.Request)
			if err != nil {
				return err
			}
			if ip != a.IP {
				return problem(409, "connectionChanged", "Return to the original connection or start again.")
			}
		}
		return next(e, a)
	}
}
func (s *Service) attemptResponse(e *core.RequestEvent, a *Attempt) error {
	response := map[string]any{"id": a.ID, "status": a.Status, "hintCode": a.Hint, "purpose": a.Purpose, "mode": a.Mode, "expiresAt": a.ExpiresAt.Unix(), "nonce": a.Nonce}
	if a.Status == "pending" && a.Terminal == "" {
		if a.Mode == "sameDevice" {
			response["launchUrl"] = "https://app.bankid.com/?autostarttoken=" + url.QueryEscape(a.Order.AutoStartToken)
		}
		remaining := int(a.ExpiresAt.Sub(s.now()).Seconds())
		if remaining < 0 {
			remaining = 0
		}
		response["qrSecondsRemaining"] = remaining
	}
	if a.Status == "accepted" && a.Purpose == "participant" {
		user, err := s.App.FindRecordById("users", a.UserID)
		if err != nil {
			return err
		}
		if user.TokenKey() != a.TokenKey || !s.validAuthentication(s.App, a.AuthenticationID, "participant", user.GetString("personalNumber"), user.Id) {
			return restartRequired()
		}
		if a.Grant == nil {
			expires := a.FinishedAt.Add(SessionLifetime)
			token, err := s.sessionToken(user, a.AuthenticationID, expires)
			if err != nil {
				return err
			}
			a.Grant = &grant{Token: token, ExpiresAt: expires.Unix()}
		}
		if a.Grant.ExpiresAt <= s.now().Unix() {
			return restartRequired()
		}
		a.Grant.Record = s.userDTO(user)
		response["grant"] = a.Grant
	}
	return e.JSON(200, response)
}

type grant struct {
	Token     string         `json:"token"`
	ExpiresAt int64          `json:"expiresAt"`
	Record    map[string]any `json:"record"`
}

func (s *Service) sessionToken(user *core.Record, authentication string, expires time.Time) (string, error) {
	return security.NewJWT(jwt.MapClaims{core.TokenClaimType: core.TokenTypeAuth, core.TokenClaimId: user.Id, core.TokenClaimCollectionId: user.Collection().Id, core.TokenClaimRefreshable: false, "authentication": authentication, "exp": expires.Unix()}, user.TokenKey()+user.Collection().AuthToken.Secret, expires.Sub(s.now()))
}
