package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

func init() { m.Register(scoliosisTrainingChoices, nil) }

func scoliosisTrainingChoices(app core.App) error {
	c, err := app.FindCollectionByNameOrId("questionOptions")
	if err != nil {
		return err
	}
	options := core.NewRecord(c)
	options.Id = "scolioptions004"
	options.Set("name", "Träningstillfällen per vecka")
	options.Set("value", []map[string]string{
		{"value": "rarely", "label": "Aldrig / sällan"},
		{"value": "once", "label": "1 gång i veckan"},
		{"value": "two_to_three", "label": "2–3 gånger i veckan"},
		{"value": "four_to_five", "label": "4–5 gånger i veckan"},
		{"value": "six_or_more", "label": "6 eller fler gånger i veckan"},
	})
	if err := app.Save(options); err != nil {
		return err
	}
	for _, id := range []string{"scoliquestion05", "scoliquestion06", "scoliquestion07", "scoliquestion08"} {
		q, err := app.FindRecordById("questions", id)
		if err != nil {
			return err
		}
		q.Set("type", "singleChoice")
		q.Set("options", options.Id)
		q.Set("settings", map[string]any{})
		if err := app.Save(q); err != nil {
			return err
		}
	}
	for _, id := range []string{"scoliquestion11", "scoliquestion13"} {
		q, err := app.FindRecordById("questions", id)
		if err != nil {
			return err
		}
		unit := "timmar per dygn"
		if id == "scoliquestion13" {
			unit = "timmar per natt"
		}
		q.Set("settings", map[string]any{"min": 0, "max": 24, "unit": unit})
		if err := app.Save(q); err != nil {
			return err
		}
	}
	return nil
}
