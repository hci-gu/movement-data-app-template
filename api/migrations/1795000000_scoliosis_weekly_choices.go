package migrations

import (
	"fmt"

	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

func init() { m.Register(scoliosisWeeklyChoices, nil) }

// Keep existing responses untouched. New responses use the template's string
// codes; the app displays historical integer answers in read-only responses.
func scoliosisWeeklyChoices(app core.App) error {
	c, err := app.FindCollectionByNameOrId("questionOptions")
	if err != nil {
		return err
	}
	options := core.NewRecord(c)
	options.Id = "scolioptions003"
	options.Set("name", "Dagar eller nätter per vecka")
	values := make([]map[string]string, 0, 8)
	for i := 0; i <= 7; i++ {
		v := fmt.Sprint(i)
		values = append(values, map[string]string{"value": v, "label": v})
	}
	options.Set("value", values)
	if err := app.Save(options); err != nil {
		return err
	}
	for _, id := range []string{"scoliquestion10", "scoliquestion12"} {
		question, err := app.FindRecordById("questions", id)
		if err != nil {
			return err
		}
		question.Set("type", "singleChoice")
		question.Set("options", options.Id)
		question.Set("settings", map[string]any{})
		if err := app.Save(question); err != nil {
			return err
		}
	}
	return nil
}
