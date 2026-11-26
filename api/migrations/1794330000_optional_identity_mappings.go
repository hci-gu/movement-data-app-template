package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

func init() { m.Register(optionalIdentityMappings, nil) }

// Preserve participant IDs, mapping revisions and encrypted evidence while
// removing the old deployment-mode fields. No database or keyring is replaced.
func optionalIdentityMappings(app core.App) error {
	for _, name := range []string{"users", "authentications", "consent_acceptances", "guardian_requests", "guardian_approvals", "dataUploads"} {
		c, err := app.FindCollectionByNameOrId(name)
		if err != nil {
			return err
		}
		renamed := map[string]string{}
		if name == "users" {
			renamed["simulationPersona"] = "identityMapping"
		}
		if name == "users" || name == "guardian_approvals" {
			renamed["simulationRevision"] = "mappingRevision"
		}
		for old, next := range renamed {
			if c.Fields.GetByName(old) != nil && c.Fields.GetByName(next) == nil {
				c.Fields.Add(&core.TextField{Name: next, Max: 48})
			}
		}
		if err = app.Save(c); err != nil {
			return err
		}
		for old, next := range renamed {
			if c.Fields.GetByName(old) == nil {
				continue
			}
			// All table and column names above are fixed migration constants.
			if _, err = app.DB().NewQuery("UPDATE [" + name + "] SET [" + next + "] = [" + old + "]").Execute(); err != nil {
				return err
			}
			c.Fields.RemoveByName(old)
		}
		c.Fields.RemoveByName("simulationRun")
		if name == "users" {
			c.RemoveIndex("idx_user_personal_number")
			c.AddIndex("idx_user_personal_number", true, "personalNumber,mappingRevision", "")
		}
		if name == "guardian_approvals" {
			c.RemoveIndex("idx_guardian_consent")
			c.AddIndex("idx_guardian_consent", true, "request,consent,mappingRevision", "")
		}
		if err = app.Save(c); err != nil {
			return err
		}
	}
	return nil
}
