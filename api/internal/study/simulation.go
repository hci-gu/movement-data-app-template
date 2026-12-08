package study

import (
	"app/internal/testidentity"

	"github.com/pocketbase/pocketbase/core"
)

func (s *Service) simulationHeaders(e *core.RequestEvent) error {
	if s.simulation != nil {
		e.Response.Header().Set("X-Study-Simulation", s.simulation.ID())
	}
	return e.Next()
}

func (s *Service) validSimulationUser(user *core.Record) bool {
	if user.GetString("simulationRun") != s.simulation.ID() {
		return false
	}
	if s.simulation == nil {
		return true
	}
	r, err := s.App.FindRecordById("test_identity_mappings", user.GetString("simulationPersona"))
	return err == nil && r.GetString("revision") == user.GetString("simulationRevision") && r.GetString("role") == "participant" && r.GetString("testPersonalNumber") == user.GetString("personalNumber")
}

// Recheck the persisted mapping when granting sessions or accepting/verifying
// consent. The provider result is always the original authenticated identity.
func (s *Service) validSimulationAuthentication(app core.App, id, role, personal, userID string) bool {
	if s.simulation == nil {
		return true
	}
	run, err := s.mappingSnapshot(app)
	if err != nil {
		return false
	}
	r, err := app.FindRecordById("authentications", id)
	if err != nil || r.GetString("simulationRun") != s.simulation.ID() || r.GetString("outcome") != "accepted" || r.GetString("purpose") != role || r.GetString("user") != userID {
		return false
	}
	var evidence AuthenticationEvidence
	return s.Config.Open("authentication:"+id, r.GetString("evidenceCipher"), &evidence) == nil && evidence.Provider == "kontoapi" && evidence.SimulationRun == s.simulation.ID() && evidence.Result != nil && evidence.Result.Status == "complete" && run.Check(evidence.Result.PersonalNumber, role, personal, evidence.Simulation)
}

func (s *Service) guardianRevision(app core.App, personal string) (string, error) {
	if s.simulation == nil {
		return "", nil
	}
	run, err := s.mappingSnapshot(app)
	if err != nil {
		return "", err
	}
	for _, p := range run.Personas() {
		if p.Role == "guardian" && p.PersonalNumber == personal {
			return p.Revision, nil
		}
	}
	return "", testidentity.ErrUnassigned
}
