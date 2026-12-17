package study

import (
	"app/internal/kontoapi"
	"context"
	"encoding/json"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"
	"time"
)

func TestGuardianFirstEnrollmentAndReturn(t *testing.T) {
	s, f, h := testService(t)
	const child = "202001010129"
	const first = "198001010123"
	const second = "198101010123"
	start := func(numbers []string, returning bool) (string, *childEnrollment) {
		key, en, err := s.beginEnrollment(childInput{child, numbers, returning})
		if err != nil {
			t.Fatal(err)
		}
		return key, en
	}
	verify := func(inv *enrollmentGuardian, number string) *Attempt {
		a, _, err := s.startInvitedGuardian(context.Background(), inv, "192.0.2.1")
		if err != nil {
			t.Fatal(err)
		}
		f.result = kontoapi.Result{Status: "complete", PersonalNumber: number}
		if err = s.advance(context.Background(), a); err != nil {
			t.Fatal(err)
		}
		return a
	}
	session := func(key string) grant {
		w := questionnaireRequest(h, "GET", "/api/enrollment/session", key, nil)
		if w.Code != 200 {
			t.Fatalf("session: %d %s", w.Code, w.Body)
		}
		var res struct{ Grant grant }
		if err := json.Unmarshal(w.Body.Bytes(), &res); err != nil {
			t.Fatal(err)
		}
		return res.Grant
	}
	key, en := start([]string{first, second}, false)
	wrong := verify(en.guardians[0], second)
	if wrong.Status != "rejected" || s.confirmInvitation(wrong, acceptInput(t, s)) == nil {
		t.Fatal("wrong guardian accepted")
	}
	for i, number := range []string{first, second} {
		a := verify(en.guardians[i], number)
		if err := s.confirmInvitation(a, acceptInput(t, s)); err != nil {
			t.Fatal(err)
		}
		if i == 0 && session(key).Token != "" {
			t.Fatal("session before second approval")
		}
	}
	g := session(key)
	if g.Token == "" || g.Record["consentRequired"] != true || g.Record["guardianRequired"] != false {
		t.Fatalf("missing restricted grant: %v", g.Record)
	}
	requireCode(t, h, "GET", "/protected-test", g.Token, nil, 403)
	requireCode(t, h, "POST", "/api/consent/accept", g.Token, acceptInput(t, s), 200)
	requireCode(t, h, "GET", "/protected-test", g.Token, nil, 204)
	requireCode(t, h, "POST", "/api/logout", g.Token, nil, 204)
	requireCode(t, h, "GET", "/api/enrollment/session", key, nil, 410)
	for _, unknown := range []bool{true, false} {
		number := second
		if unknown {
			number = "197001010123"
		}
		key, relogin := start([]string{number}, true)
		a := verify(relogin.guardians[0], number)
		err := s.confirmInvitation(a, AcceptanceInput{})
		if unknown {
			if err == nil {
				t.Fatal("unlinked guardian signed in")
			}
			continue
		}
		if err != nil {
			t.Fatal(err)
		}
		returned := session(key)
		if returned.Record["id"] != g.Record["id"] || returned.ExpiresAt != a.FinishedAt.Add(2*time.Hour).Unix() {
			t.Fatal("incorrect account or session expiry")
		}
		requireCode(t, h, "GET", "/protected-test", returned.Token, nil, 204)
		clock := s.now
		s.now = func() time.Time { return time.Unix(returned.ExpiresAt, 0) }
		requireCode(t, h, "GET", "/api/me", returned.Token, nil, 401)
		s.now = clock
		requireCode(t, h, "POST", "/api/consent/withdraw", returned.Token, nil, 204)
	}
	_, old := start([]string{first}, true)
	if s.confirmInvitation(verify(old.guardians[0], first), AcceptanceInput{}) == nil {
		t.Fatal("withdrawn consent allowed return")
	}
}

func TestEnrollmentRoutesAndParticipantMatch(t *testing.T) {
	s, f, h := testService(t)
	// Midnight in Sweden is still the previous date in UTC.
	s.now = func() time.Time { return time.Date(2026, 12, 16, 23, 0, 0, 0, time.UTC) }
	for _, tc := range []struct {
		number   string
		guardian bool
	}{{"20261217-1237", true}, {"20111218-1233", true}, {"20111217-1234", false}, {"19000101-1238", false}} {
		w := questionnaireRequest(h, "POST", "/api/enrollment/route", "", childInput{PersonalNumber: tc.number})
		var result struct{ GuardianRequired bool }
		if w.Code != 200 || json.Unmarshal(w.Body.Bytes(), &result) != nil || result.GuardianRequired != tc.guardian {
			t.Fatalf("wrong route %s %s", tc.number, w.Body)
		}
	}
	for _, number := range []string{"", "20111218-1234", "20110230-1234"} {
		requireCode(t, h, "POST", "/api/enrollment/route", "", childInput{PersonalNumber: number}, 400)
		requireCode(t, h, "POST", "/api/bankid/attempts", "", StartInput{ClientSecret: randomSecret(), Mode: "qr", PersonalNumber: number}, 400)
	}
	a, err := s.Start(context.Background(), StartInput{ClientSecret: randomSecret(), Mode: "qr", PersonalNumber: "199001010123"}, "192.0.2.1")
	if err != nil {
		t.Fatal(err)
	}
	f.result = kontoapi.Result{Status: "complete", PersonalNumber: "199101010123"}
	if err = s.advance(context.Background(), a); err != nil || a.Status != "rejected" || a.UserID != "" {
		t.Fatal("participant mismatch", err)
	}
}

func TestSoleGuardianBrowserEnrollsChild(t *testing.T) {
	s, f, h := testService(t)
	start := questionnaireRequest(h, "POST", "/api/enrollment/guardians", "", childInput{
		PersonalNumber: "20200101-0129", Guardians: []string{"19800101-0126"},
	})
	var enrollment struct {
		Credential string
		Links      []string
	}
	if start.Code != 201 || json.Unmarshal(start.Body.Bytes(), &enrollment) != nil || len(enrollment.Links) != 1 {
		t.Fatal("missing invitation", start.Code)
	}
	link, err := url.Parse(enrollment.Links[0])
	if err != nil {
		t.Fatal(err)
	}
	launch := httptest.NewRecorder()
	h.ServeHTTP(launch, httptest.NewRequest("GET", link.Path, nil))
	cookies := launch.Result().Cookies()
	if launch.Code != 200 || len(cookies) != 1 || !cookies[0].HttpOnly || !cookies[0].Secure {
		t.Fatal("missing browser credential", launch.Code)
	}
	a, err := s.owned(cookies[0].Value)
	if err != nil {
		t.Fatal(err)
	}
	f.result = kontoapi.Result{Status: "complete", PersonalNumber: "198001010126"}
	if err = s.advance(context.Background(), a); err != nil {
		t.Fatal(err)
	}
	view := httptest.NewRequest("GET", link.Path+"/return", nil)
	view.AddCookie(cookies[0])
	review := httptest.NewRecorder()
	h.ServeHTTP(review, view)
	if !strings.Contains(review.Body.String(), "Bekräfta samtycke") {
		t.Fatal("missing guardian consent screen")
	}
	doc := acceptInput(t, s)
	form := url.Values{"csrf": {a.Nonce}, "accept": {"yes"}, "consentTextId": {doc.Version}, "documentHash": {doc.DocumentHash}}
	for range 2 {
		post := httptest.NewRequest("POST", link.Path+"/approve", strings.NewReader(form.Encode()))
		post.Header.Set("Content-Type", "application/x-www-form-urlencoded")
		post.AddCookie(cookies[0])
		result := httptest.NewRecorder()
		h.ServeHTTP(result, post)
		if !strings.Contains(result.Body.String(), "Samtycket har registrerats") {
			t.Fatalf("guardian confirmation failed: %s", result.Body)
		}
	}
	requireCode(t, h, "GET", "/api/enrollment/session", cookies[0].Value, nil, 410)
	response := questionnaireRequest(h, "GET", "/api/enrollment/session", enrollment.Credential, nil)
	var session struct{ Grant grant }
	if json.Unmarshal(response.Body.Bytes(), &session) != nil || session.Grant.Token == "" || session.Grant.Record["guardianEnrollment"] != true {
		t.Fatal("missing child's restricted session")
	}
	requireCode(t, h, "POST", "/api/logout", session.Grant.Token, nil, 204)
	acceptances, err := s.App.FindAllRecords("consent_acceptances")
	if err != nil || len(acceptances) != 0 {
		t.Fatal("leaving the child consent screen created an acceptance")
	}
}
