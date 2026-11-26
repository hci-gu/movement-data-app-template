package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

func init() {
	m.Register(func(app core.App) error {
		users, err := app.FindCollectionByNameOrId("users")
		if err != nil {
			return err
		}
		users.Fields.Add(&core.BoolField{Name: "testLogin"})
		users.Fields.GetByName("personalNumber").(*core.TextField).Required = false
		users.RemoveIndex("idx_user_personal_number")
		users.AddIndex("idx_user_personal_number", true, "personalNumber,mappingRevision", "personalNumber != ''")
		return app.Save(users)
	}, nil)
}
