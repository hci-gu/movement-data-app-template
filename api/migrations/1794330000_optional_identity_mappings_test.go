package migrations

import (
	"testing"

	"github.com/pocketbase/pocketbase"
	"github.com/pocketbase/pocketbase/core"
)

func TestOptionalMappingsPreserveExistingData(t *testing.T) {
	app := pocketbase.NewWithConfig(pocketbase.Config{DefaultDataDir: t.TempDir()})
	if err := app.Bootstrap(); err != nil {
		t.Fatal(err)
	}
	defer app.ResetBootstrapState()
	if err := app.RunAllMigrations(); err != nil {
		t.Fatal(err)
	}
	// Recreate the legacy fields on an already populated database.
	users, _ := app.FindCollectionByNameOrId("users")
	users.Fields.Add(&core.TextField{Name: "simulationRun"}, &core.TextField{Name: "simulationPersona"}, &core.TextField{Name: "simulationRevision"})
	if err := app.Save(users); err != nil {
		t.Fatal(err)
	}
	u := core.NewRecord(users)
	u.SetPassword("migration-test-password")
	u.Set("personalNumber", "201201010004")
	u.Set("simulationRun", "old-run")
	u.Set("simulationPersona", "existing-mapping")
	u.Set("simulationRevision", "existing-revision")
	if err := app.Save(u); err != nil {
		t.Fatal(err)
	}
	tokenKey := u.TokenKey()
	collection, _ := app.FindCollectionByNameOrId("test_identity_mappings")
	mapping := core.NewRecord(collection)
	mapping.Set("realPersonalNumber", "198001012384")
	mapping.Set("testPersonalNumber", "201201010004")
	mapping.Set("role", "participant")
	mapping.Set("revision", "existing-revision")
	if err := app.Save(mapping); err != nil {
		t.Fatal(err)
	}
	collection, _ = app.FindCollectionByNameOrId("authentications")
	auth := core.NewRecord(collection)
	auth.Set("user", u.Id)
	auth.Set("attemptId", "existing-attempt")
	auth.Set("purpose", "participant")
	auth.Set("outcome", "accepted")
	auth.Set("evidenceCipher", "unchanged-encrypted-evidence")
	if err := app.Save(auth); err != nil {
		t.Fatal(err)
	}
	for range 2 {
		if err := app.RunInTransaction(optionalIdentityMappings); err != nil {
			t.Fatal(err)
		}
	}
	saved, err := app.FindRecordById("users", u.Id)
	if err != nil || saved.GetString("identityMapping") != "existing-mapping" || saved.GetString("mappingRevision") != "existing-revision" || saved.TokenKey() != tokenKey {
		t.Fatal("participant identity or session changed")
	}
	saved, err = app.FindRecordById("test_identity_mappings", mapping.Id)
	if err != nil || saved.GetString("revision") != "existing-revision" {
		t.Fatal("mapping changed")
	}
	saved, err = app.FindRecordById("authentications", auth.Id)
	if err != nil || saved.GetString("evidenceCipher") != "unchanged-encrypted-evidence" || saved.GetString("user") != u.Id {
		t.Fatal("authentication evidence changed")
	}
	for _, name := range []string{"users", "authentications", "consent_acceptances", "guardian_requests", "guardian_approvals", "dataUploads"} {
		c, err := app.FindCollectionByNameOrId(name)
		if err != nil {
			t.Fatal(err)
		}
		for _, field := range []string{"simulationRun", "simulationPersona", "simulationRevision"} {
			if c.Fields.GetByName(field) != nil {
				t.Fatalf("legacy field remains: %s.%s", name, field)
			}
		}
	}
}
