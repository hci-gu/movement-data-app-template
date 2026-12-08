package study

import (
	"context"
	"database/sql"
	"errors"
	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase/core"
)

// The caller places the returned credential in a request-scoped HttpOnly cookie.
func (s *Service) startGuardian(ctx context.Context, request *core.Record, ip string) (*Attempt, string, error) {
	s.startMu.Lock()
	defer s.startMu.Unlock()
	user, err := s.App.FindRecordById("users", request.GetString("user"))
	if err != nil {
		return nil, "", err
	}
	if !s.activeConsent(s.App, user) || adult(user.GetString("personalNumber"), s.now()) {
		return nil, "", problem(409, "requestUnavailable", "Guardian approval is no longer required.")
	}
	secret := randomSecret()
	a := &Attempt{ID: attemptID(secret), SecretHash: hash(secret), Purpose: "guardian", Mode: "qr", GuardianRequestID: request.Id, UserID: user.Id, IP: ip, Nonce: randomSecret(), Status: "pending", StartedAt: s.now(), ExpiresAt: s.now().Add(AttemptLifetime)}
	a.ExpectedGuardian = request.GetString("personalNumber")
	if err := s.assignedGuardian(s.App, a.ExpectedGuardian); err != nil {
		return nil, "", problem(400, "testIdentityUnassigned", "No test identity is assigned to this guardian.")
	}
	a, err = s.startOrder(ctx, a)
	if err != nil {
		return nil, "", err
	}
	return a, a.ID + "." + secret, nil
}
func (s *Service) approveGuardian(a *Attempt, in AcceptanceInput, consentID string) error {
	if a.Status != "accepted" || a.Purpose != "guardian" || !s.alive(a) {
		return restartRequired()
	}
	return s.App.RunInTransaction(func(tx core.App) error {
		request, err := tx.FindRecordById("guardian_requests", a.GuardianRequestID)
		if err != nil {
			return err
		}
		if a.PersonalNumber != request.GetString("personalNumber") || !adult(a.PersonalNumber, s.now()) {
			return problem(403, "guardianMismatch", "Authenticate as the requested guardian.")
		}
		if !s.validSimulationAuthentication(tx, a.AuthenticationID, "guardian", a.PersonalNumber, request.GetString("user")) {
			return problem(403, "guardianMismatch", "Identifiera dig igen.")
		}
		user, err := tx.FindRecordById("users", request.GetString("user"))
		if err != nil {
			return err
		}
		consent, err := s.activeAcceptance(tx, user)
		if err != nil || consent.Id != consentID || adult(user.GetString("personalNumber"), s.now()) {
			return problem(409, "consentChanged", "Participant consent changed. Reopen the invitation.")
		}
		doc, err := currentDocument(tx)
		if err != nil {
			return err
		}
		if doc.Id != in.Version || doc.GetString("documentHash") != in.DocumentHash {
			return problem(409, "consentChanged", "Review the current consent before approving.")
		}
		revision, err := s.guardianRevision(tx, a.PersonalNumber)
		if err != nil {
			return err
		}
		if _, err = tx.FindFirstRecordByFilter("guardian_approvals", "request={:request} && consent={:consent} && simulationRevision={:revision}", dbx.Params{"request": request.Id, "consent": consent.Id, "revision": revision}); err == nil {
			return nil
		} else if !errors.Is(err, sql.ErrNoRows) {
			return err
		}
		r, err := newRecord(tx, "guardian_approvals")
		if err != nil {
			return err
		}
		now := s.now().Unix()
		r.Set("request", request.Id)
		r.Set("simulationRun", s.simulation.ID())
		r.Set("simulationRevision", revision)
		r.Set("consent", consent.Id)
		r.Set("authentication", a.AuthenticationID)
		r.Set("requestKey", a.AuthenticationID+":"+consent.Id)
		r.Set("acceptedAt", now)
		if err = tx.Save(r); err != nil {
			return err
		}
		evidence := ConsentEvidence{SimulationRun: s.simulation.ID(), Method: "guardianWebApproval", Document: documentDTO(doc), AuthenticationID: a.AuthenticationID, PersonalNumber: a.PersonalNumber, ParticipantID: user.Id, GuardianRequestID: request.Id, ParticipantConsentID: consent.Id, AcceptedAt: now}
		cipher, err := s.Config.Seal("guardian:"+r.Id, evidence)
		if err != nil {
			return err
		}
		r.Set("evidenceCipher", cipher)
		return tx.Save(r)
	})
}
