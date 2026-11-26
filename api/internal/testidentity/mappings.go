// Package testidentity applies optional personal-number overrides after BankID
// authenticates the real actor. Unmapped identities pass through unchanged.
package testidentity

import (
	"errors"
	"regexp"
	"strings"
	"time"
)

type Persona struct {
	Revision            string `json:"revision"`
	ID                  string `json:"id"`
	Role                string `json:"role"`
	PersonalNumber      string `json:"personalNumber"`
	ActorPersonalNumber string `json:"actorPersonalNumber"`
}

// Mappings is an immutable snapshot of the current identity overrides.
type Mappings struct {
	personas []Persona
}

// Mapping accompanies the original, unmodified provider evidence.
type Mapping struct {
	Revision       string `json:"revision"`
	PersonaID      string `json:"personaId"`
	Role           string `json:"role"`
	PersonalNumber string `json:"personalNumber"`
}

var idPattern = regexp.MustCompile(`^[a-zA-Z0-9_-]{1,48}$`)
var personalPattern = regexp.MustCompile(`^[0-9]{12}$`)

func ValidPersonal(value string, now time.Time) bool {
	if !personalPattern.MatchString(value) {
		return false
	}
	birth, err := time.Parse("20060102", value[:8])
	return err == nil && !birth.After(now.UTC())
}

func New(personas []Persona) (*Mappings, error) {
	ids, numbers, actors := map[string]bool{}, map[string]bool{}, map[string]bool{}
	for _, p := range personas {
		if !idPattern.MatchString(p.ID) || (p.Role != "participant" && p.Role != "guardian") || !ValidPersonal(p.PersonalNumber, time.Now()) || !ValidPersonal(p.ActorPersonalNumber, time.Now()) {
			return nil, errors.New("invalid persona: use an ID, participant/guardian role and two valid 12-digit identities")
		}
		if ids[p.ID] || numbers[p.PersonalNumber] || (p.Role == "participant" && actors[p.ActorPersonalNumber]) {
			return nil, errors.New("mapping IDs and effective identities must be unique; each actor can have one participant mapping")
		}
		ids[p.ID], numbers[p.PersonalNumber] = true, true
		if p.Role == "participant" {
			actors[p.ActorPersonalNumber] = true
		}
	}
	for _, p := range personas {
		if numbers[p.ActorPersonalNumber] {
			return nil, errors.New("test identities must differ from every real actor identity")
		}
	}
	return &Mappings{personas: append([]Persona(nil), personas...)}, nil
}

func (m *Mappings) Personas() []Persona { return append([]Persona(nil), m.personas...) }

func (m *Mappings) Resolve(actor, role, expected string) (string, *Mapping) {
	for _, p := range m.personas {
		if p.Role == role && p.ActorPersonalNumber == actor && (role != "guardian" || p.PersonalNumber == expected) {
			return p.PersonalNumber, &Mapping{PersonaID: p.ID, Role: role, PersonalNumber: p.PersonalNumber, Revision: p.Revision}
		}
	}
	return actor, nil
}

// Check binds stored mapping metadata back to the actual authenticated actor.
func (m *Mappings) Check(actor, role, expected string, recorded *Mapping) bool {
	personal, resolved := m.Resolve(actor, role, expected)
	if personal != expected {
		return false
	}
	if resolved == nil || recorded == nil {
		return resolved == nil && recorded == nil
	}
	return *recorded == *resolved
}

func Role(purpose string) string {
	if strings.EqualFold(purpose, "guardian") {
		return "guardian"
	}
	return "participant"
}
