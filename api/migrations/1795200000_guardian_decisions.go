package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

func init() {
	m.Register(func(app core.App) error {
		requests, err := app.FindCollectionByNameOrId("guardian_requests")
		if err != nil {
			return err
		}
		c := core.NewBaseCollection("guardian_decisions")
		c.Fields.Add(&core.AutodateField{Name: "created", OnCreate: true}, &core.RelationField{Name: "request", CollectionId: requests.Id, Required: true, MaxSelect: 1},
			&core.TextField{Name: "version", Required: true}, &core.TextField{Name: "withdrawal"},
			&core.TextField{Name: "authentication", Required: true}, &core.TextField{Name: "evidenceCipher", Max: 4000000, Hidden: true, Required: true})
		c.AddIndex("idx_guardian_decision_auth", true, "authentication", "")
		c.AddIndex("idx_guardian_decision_request", false, "request, version, withdrawal", "")
		return app.Save(c)
	}, nil)
}
