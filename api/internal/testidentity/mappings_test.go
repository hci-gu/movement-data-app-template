package testidentity

import "testing"

func TestAssignmentsAreImmutableAndRoleBound(t *testing.T) {
	personas := []Persona{
		{ID: "child", Role: "participant", PersonalNumber: "201201010004", ActorPersonalNumber: "198001012384"},
		{ID: "parent", Role: "guardian", PersonalNumber: "197001010001", ActorPersonalNumber: "198201012384"},
	}
	run, err := New(personas)
	if err != nil {
		t.Fatal(err)
	}
	personas[0].PersonalNumber = "200101010004"
	number, _ := run.Resolve("198001012384", "participant", "")
	if number != "201201010004" {
		t.Fatal("configuration was not snapshotted")
	}
	if number, _ := run.Resolve("198001012384", "guardian", "197001010001"); number != "198001012384" {
		t.Fatal("allowlisted participant became another tester's guardian")
	}
	if number, _ := run.Resolve("198201012384", "guardian", "197201010002"); number != "198201012384" {
		t.Fatal("guardian role crossed invitations")
	}
	if number, _ := run.Resolve("198201012384", "participant", ""); number != "198201012384" {
		t.Fatal("guardian acquired participant role")
	}
}

func TestInvalidAssignmentsFailClosed(t *testing.T) {
	for _, kind := range []string{"duplicate-id", "duplicate-number", "duplicate-actor", "real-equals-fake", "invalid-date", "future-date", "wrong-role"} {
		t.Run(kind, func(t *testing.T) {
			personas := []Persona{
				{ID: "one", Role: "participant", PersonalNumber: "200101010004", ActorPersonalNumber: "198001012384"},
				{ID: "two", Role: "guardian", PersonalNumber: "197001010001", ActorPersonalNumber: "198201012384"},
			}
			switch kind {
			case "duplicate-id":
				personas[1].ID = "one"
			case "duplicate-number":
				personas[1].PersonalNumber = personas[0].PersonalNumber
			case "duplicate-actor":
				personas[1].Role = "participant"
				personas[1].ActorPersonalNumber = personas[0].ActorPersonalNumber
			case "real-equals-fake":
				personas[1].PersonalNumber = personas[0].ActorPersonalNumber
			case "invalid-date":
				personas[0].PersonalNumber = "200102300004"
			case "future-date":
				personas[0].PersonalNumber = "299901010004"
			case "wrong-role":
				personas[0].Role = "admin"
			}
			if _, err := New(personas); err == nil {
				t.Fatal("invalid assignment accepted")
			}
		})
	}
}
