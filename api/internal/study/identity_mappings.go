package study

import (
	"app/internal/testidentity"
	"strings"
	"time"

	validation "github.com/pocketbase/ozzo-validation/v4"
	"github.com/pocketbase/pocketbase/apis"
	"github.com/pocketbase/pocketbase/core"
)

// Recheck the persisted mapping when granting sessions or accepting/verifying
// consent. The provider result is always the original authenticated identity.
func (s *Service) validAuthentication(app core.App, id, role, personal, userID string) bool {
	r, err := app.FindRecordById("authentications", id)
	if err != nil || r.GetString("outcome") != "accepted" || r.GetString("purpose") != role || r.GetString("user") != userID {
		return false
	}
	var evidence AuthenticationEvidence
	if s.Config.Open("authentication:"+id, r.GetString("evidenceCipher"), &evidence) != nil {
		return false
	}
	if evidence.Provider == "testLogin" {
		user, err := app.FindRecordById("users", userID)
		return err == nil && role == "participant" && personal == "" && user.GetString("personalNumber") == "" && user.GetBool("testLogin") && evidence.TestLogin != nil && evidence.TestLogin.ParticipantID == userID && evidence.TestLogin.TokenKeyHash == hash(user.TokenKey()) && evidence.Result == nil && evidence.IdentityMapping == nil
	}
	run, err := s.mappingSnapshot(app)
	return err == nil && evidence.Provider == "kontoapi" && evidence.TestLogin == nil && evidence.Result != nil && evidence.Result.Status == "complete" && run.Check(evidence.Result.PersonalNumber, role, personal, evidence.IdentityMapping)
}

func mappingPersona(r *core.Record) testidentity.Persona {
	return testidentity.Persona{ID: r.Id, Role: r.GetString("role"), ActorPersonalNumber: r.GetString("realPersonalNumber"), PersonalNumber: r.GetString("testPersonalNumber"), Revision: r.GetString("revision")}
}

func (s *Service) mappingSnapshot(app core.App) (*testidentity.Mappings, error) {
	rows, err := app.FindAllRecords("test_identity_mappings")
	if err != nil {
		return nil, err
	}
	var personas []testidentity.Persona
	for _, r := range rows {
		personas = append(personas, mappingPersona(r))
	}
	return testidentity.New(personas)
}

func (s *Service) guardianRevision(app core.App, personal string) (string, error) {
	run, err := s.mappingSnapshot(app)
	if err != nil {
		return "", err
	}
	for _, p := range run.Personas() {
		if p.Role == "guardian" && p.PersonalNumber == personal {
			return p.Revision, nil
		}
	}
	return "", nil
}

// Collection rules restrict all reads/writes to PocketBase superusers. Revisions
// are server-owned: edits or deletion immediately revoke the previous mapping.
func (s *Service) registerIdentityMappings() {
	validate := func(e *core.RecordEvent) error {
		fieldErrors := validation.Errors{}
		for _, field := range []string{"realPersonalNumber", "testPersonalNumber"} {
			value := strings.TrimSpace(e.Record.GetString(field))
			if len(value) == 13 && value[8] == '-' {
				value = value[:8] + value[9:]
			}
			e.Record.Set(field, value)
			if !testidentity.ValidPersonal(value, time.Now()) {
				fieldErrors[field] = validation.NewError("validation_personal_number", "Use YYYYMMDDXXXX or YYYYMMDD-XXXX with a valid birth date that is not in the future.")
			}
		}
		if role := e.Record.GetString("role"); role != "participant" && role != "guardian" {
			fieldErrors["role"] = validation.NewError("validation_role", "Select participant or guardian.")
		}
		if len(fieldErrors) != 0 {
			return apis.NewBadRequestError("Check the highlighted mapping fields.", fieldErrors)
		}
		e.Record.Set("revision", randomSecret())
		rows, err := e.App.FindAllRecords("test_identity_mappings")
		if err != nil {
			return err
		}
		var personas []testidentity.Persona
		for _, r := range rows {
			if r.Id != e.Record.Id {
				personas = append(personas, mappingPersona(r))
			}
		}
		personas = append(personas, mappingPersona(e.Record))
		if _, err = testidentity.New(personas); err != nil {
			return apis.NewBadRequestError("Cannot save test identity mapping: "+err.Error(), nil)
		}
		return e.Next()
	}
	s.App.OnRecordCreate("test_identity_mappings").BindFunc(validate)
	s.App.OnRecordUpdate("test_identity_mappings").BindFunc(validate)
}
