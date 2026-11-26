package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

func init() {
	m.Register(requireParticipantIdentity, nil)
}

func requireParticipantIdentity(app core.App) error {
	users, err := app.FindCollectionByNameOrId("users")
	if err != nil {
		return err
	}
	// Restore the identity requirement for new/updated records without rewriting
	// historical accounts, their evidence or uploaded data. The old marker and
	// partial unique index remain solely to retain those existing records.
	users.Fields.GetByName("personalNumber").(*core.TextField).Required = true
	return app.Save(users)
}
