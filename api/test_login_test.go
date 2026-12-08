package main

import (
	"app/internal/questionnaires"
	"app/internal/study"
	"bytes"
	"compress/gzip"
	"encoding/json"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/pocketbase/pocketbase/apis"
)

func TestReviewLoginCreatesIsolatedAccountsAndSupportsRealUploads(t *testing.T) {
	app := uploadApp(t)
	cfg := study.Config{Environment: "disabled", ActiveKey: "test", EncryptionKeys: map[string][]byte{"test": bytes.Repeat([]byte{1}, 32)}}
	svc, err := study.Open(app, cfg)
	if err != nil {
		t.Fatal(err)
	}
	study.ProtectRecords(app)
	if _, err = study.PublishConsent(app, "review-v1", "Consent", "I agree."); err != nil {
		t.Fatal(err)
	}
	r, err := apis.NewRouter(app)
	if err != nil {
		t.Fatal(err)
	}
	svc.RegisterRoutes(r)
	registerDataRoutes(app, r, svc.RequireSession, svc.RequireConsent)
	h, err := r.BuildMux()
	if err != nil {
		t.Fatal(err)
	}
	request := func(method, path, token string, body any, code int) *httptest.ResponseRecorder {
		t.Helper()
		raw, _ := json.Marshal(body)
		req := httptest.NewRequest(method, path, bytes.NewReader(raw))
		req.Header.Set("Content-Type", "application/json")
		if token != "" {
			req.Header.Set("Authorization", "Bearer "+token)
		}
		w := httptest.NewRecorder()
		h.ServeHTTP(w, req)
		if w.Code != code {
			t.Fatalf("%s %s: %d want %d: %s", method, path, w.Code, code, w.Body)
		}
		return w
	}
	type loginGrant struct {
		Token  string
		Record struct {
			ID, PersonalNumber                           string
			TestLogin, ConsentRequired, GuardianRequired bool
		}
	}
	login := func(secret string) loginGrant {
		t.Helper()
		w := request("POST", "/api/test-login", "", map[string]any{"clientSecret": secret, "userId": "must-be-ignored", "personalNumber": "200001012384"}, 200)
		var g loginGrant
		if err := json.Unmarshal(w.Body.Bytes(), &g); err != nil {
			t.Fatal(err)
		}
		if g.Record.ID == "" || g.Record.ID == "must-be-ignored" || g.Record.PersonalNumber != "" || !g.Record.TestLogin || !g.Record.ConsentRequired || g.Record.GuardianRequired {
			t.Fatal("wrong review account grant")
		}
		return g
	}
	request("POST", "/api/test-login", "", map[string]any{"clientSecret": "bad"}, 400)
	first := login(strings.Repeat("a", 43))
	retry := login(strings.Repeat("a", 43))
	second := login(strings.Repeat("b", 43))
	if first.Record.ID != retry.Record.ID || first.Record.ID == second.Record.ID {
		t.Fatal("retry duplicated account or separate logins share an account")
	}
	u, err := app.FindRecordById("users", first.Record.ID)
	if err != nil || !u.GetBool("testLogin") {
		t.Fatal("missing database account")
	}
	auths, _ := app.FindAllRecords("authentications")
	if len(auths) != 2 {
		t.Fatal("retry created extra authentication")
	}
	for _, auth := range auths {
		var evidence study.AuthenticationEvidence
		if err := cfg.Open("authentication:"+auth.Id, auth.GetString("evidenceCipher"), &evidence); err != nil {
			t.Fatal(err)
		}
		if evidence.Provider != "testLogin" || evidence.Result != nil || evidence.TestLogin == nil || evidence.TestLogin.ParticipantID != auth.GetString("user") {
			t.Fatal("test login was recorded as BankID")
		}
	}
	request("GET", "/api/me", first.Token, nil, 200)
	request("GET", "/api/collections/questionnaires/records", first.Token, nil, 403)
	request("POST", "/data", first.Token, map[string]any{}, 403)
	w := request("GET", "/api/consent/current", first.Token, nil, 200)
	var document struct{ Document study.Document }
	if err := json.Unmarshal(w.Body.Bytes(), &document); err != nil {
		t.Fatal(err)
	}
	request("POST", "/api/consent/accept", first.Token, map[string]any{"consentTextId": document.Document.ID, "documentHash": document.Document.DocumentHash, "acceptanceRequestId": strings.Repeat("c", 43)}, 200)
	request("GET", "/api/consent/receipt", first.Token, nil, 200)
	request("GET", "/api/collections/questionnaires/records", first.Token, nil, 200)
	request("GET", "/api/movement/window", first.Token, nil, 409)
	w = request("POST", "/api/collections/answers/records", first.Token, map[string]any{
		"user": first.Record.ID, "questionnaire": questionnaires.ScoliosisID,
		"answers": map[string]any{questionnaires.TreatmentID: "surgery", questionnaires.SurgeryDateID: "2025-01-15", "scoliquestion05": "rarely", "scoliquestion06": "rarely", "scoliquestion09": "under_1h"},
	}, 200)
	var answer struct{ User string }
	if err := json.Unmarshal(w.Body.Bytes(), &answer); err != nil || answer.User != first.Record.ID {
		t.Fatal("answer not linked to review account")
	}
	request("GET", "/api/movement/window", first.Token, nil, 200)
	data := []DataItem{{Value: Value{"10"}, DateFrom: time.Now().Add(-2 * time.Hour).UTC().Format(time.RFC3339), DateTo: time.Now().Add(-time.Hour).UTC().Format(time.RFC3339), DataType: "STEPS", Unit: "COUNT", PlatformType: "ios"}}
	request("POST", "/data", first.Token, map[string]any{"userId": second.Record.ID, "chunkIndex": 0, "data": data}, 403)
	raw, _ := json.Marshal(map[string]any{"userId": first.Record.ID, "chunkIndex": 0, "data": data})
	var compressed bytes.Buffer
	gz := gzip.NewWriter(&compressed)
	_, _ = gz.Write(raw)
	_ = gz.Close()
	req := httptest.NewRequest("POST", "/data", &compressed)
	req.Header.Set("Authorization", "Bearer "+first.Token)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Content-Encoding", "gzip")
	w = httptest.NewRecorder()
	h.ServeHTTP(w, req)
	if w.Code != 200 {
		t.Fatalf("review upload: %d %s", w.Code, w.Body)
	}
	uploads, err := app.FindAllRecords("dataUploads")
	if err != nil || len(uploads) != 1 || uploads[0].GetString("user") != first.Record.ID {
		t.Fatal("upload not linked to review account")
	}
	state, err := loadUploadState(first.Record.ID)
	if err != nil {
		t.Fatal(err)
	}
	samples, err := readDataFromSession(first.Record.ID, state.SessionID)
	if err != nil || len(samples) != 1 {
		t.Fatal("review data not stored")
	}
	request("POST", "/api/consent/withdraw", first.Token, nil, 204)
	request("GET", "/api/me", first.Token, nil, 401)
	request("POST", "/api/test-login", "", map[string]any{"clientSecret": strings.Repeat("a", 43)}, 401)
	request("GET", "/api/me", second.Token, nil, 200)
	request("POST", "/api/logout", second.Token, nil, 204)
	request("GET", "/api/me", second.Token, nil, 401)
	request("POST", "/api/test-login", "", map[string]any{"clientSecret": strings.Repeat("b", 43)}, 401)
}
