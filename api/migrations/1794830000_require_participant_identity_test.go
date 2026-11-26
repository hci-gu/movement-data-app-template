package migrations

import (
	"testing"

	"github.com/pocketbase/pocketbase"
	"github.com/pocketbase/pocketbase/core"
)

func TestRequiredIdentityPreservesHistoricalAccounts(t *testing.T) {
	app := pocketbase.NewWithConfig(pocketbase.Config{DefaultDataDir: t.TempDir()})
	if err := app.Bootstrap(); err != nil {
		t.Fatal(err)
	}
	defer app.ResetBootstrapState()
	if err := app.RunAllMigrations(); err != nil {
		t.Fatal(err)
	}
	users, err := app.FindCollectionByNameOrId("users")
	if err != nil {
		t.Fatal(err)
	}
	users.Fields.GetByName("personalNumber").(*core.TextField).Required = false
	if err := app.Save(users); err != nil {
		t.Fatal(err)
	}
	var oldIDs []string
	for range 2 {
		u := core.NewRecord(users)
		u.Set("testLogin", true)
		u.SetPassword("historical-account-password")
		if err := app.Save(u); err != nil {
			t.Fatal(err)
		}
		oldIDs = append(oldIDs, u.Id)
	}
	for range 2 {
		if err := app.RunInTransaction(requireParticipantIdentity); err != nil {
			t.Fatal(err)
		}
	}
	for _, id := range oldIDs {
		u, err := app.FindRecordById("users", id)
		if err != nil || u.GetString("personalNumber") != "" || !u.GetBool("testLogin") {
			t.Fatal("historical account changed")
		}
	}
	users, err = app.FindCollectionByNameOrId("users")
	if err != nil {
		t.Fatal(err)
	}
	u := core.NewRecord(users)
	u.SetPassword("new-account-password")
	u.Set("testLogin", true)
	if err := app.Save(u); err == nil {
		t.Fatal("account without personal number was accepted")
	}
	u.Set("personalNumber", "200001012384")
	if err := app.Save(u); err != nil {
		t.Fatal(err)
	}
	// The reversal must repair an already migrated database without losing IDs.
	for range 2 {
		if err := app.RunInTransaction(restoreTestLogin); err != nil {
			t.Fatal(err)
		}
	}
	users, err = app.FindCollectionByNameOrId("users")
	if err != nil {
		t.Fatal(err)
	}
	for range 2 {
		reviewer := core.NewRecord(users)
		reviewer.Set("testLogin", true)
		reviewer.SetPassword("restored-reviewer-password")
		if err := app.Save(reviewer); err != nil {
			t.Fatal(err)
		}
	}
	for _, id := range append(oldIDs, u.Id) {
		if _, err := app.FindRecordById("users", id); err != nil {
			t.Fatal("restoration lost an existing account")
		}
	}
}
