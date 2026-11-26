package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

func init() {
	m.Register(restoreTestLogin, nil)
}

func restoreTestLogin(app core.App) error {
	users, err := app.FindCollectionByNameOrId("users")
	if err != nil {
		return err
	}
	// Also repair databases that already applied the temporary removal migration.
	// Test accounts have no personal number; ordinary BankID still verifies one.
	users.Fields.GetByName("personalNumber").(*core.TextField).Required = false
	return app.Save(users)
}
