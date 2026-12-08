package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

func init() {
	m.Register(func(app core.App) error {
		for _, name := range []string{"users", "authentications", "consent_acceptances", "guardian_requests", "guardian_approvals", "dataUploads"} {
			c, err := app.FindCollectionByNameOrId(name)
			if err != nil {
				return err
			}
			c.Fields.Add(&core.TextField{Name: "simulationRun", Max: 48})
			if name == "users" {
				c.Fields.Add(&core.TextField{Name: "simulationPersona", Max: 48})
			}
			if name == "guardian_approvals" {
				c.Fields.Add(&core.TextField{Name: "simulationRevision", Max: 48})
				c.RemoveIndex("idx_guardian_consent")
				c.AddIndex("idx_guardian_consent", true, "request,consent,simulationRevision", "")
			}
			if err := app.Save(c); err != nil {
				return err
			}
		}
		return nil
	}, nil)
}
