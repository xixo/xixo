package link

import (
	"bytes"
	"context"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestUploadSendsTheFileAsTheSignedInPerson(t *testing.T) {
	file := filepath.Join(t.TempDir(), "holiday.mov")
	body := bytes.Repeat([]byte("frame"), 2000)
	if err := os.WriteFile(file, body, 0o600); err != nil {
		t.Fatal(err)
	}

	var got struct {
		token, path, resource, name string
		size                        int
	}

	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/uploads" || r.Method != http.MethodPost {
			t.Errorf("asked %s %s", r.Method, r.URL.Path)
		}

		got.token = r.Header.Get("Authorization")
		if err := r.ParseMultipartForm(1 << 20); err != nil {
			t.Fatal(err)
		}

		got.path = r.FormValue("path")
		got.resource = r.FormValue("resource")
		part, header, err := r.FormFile("file")
		if err != nil {
			t.Fatal(err)
		}
		sent, _ := io.ReadAll(part)
		got.size = len(sent)
		got.name = header.Filename

		w.WriteHeader(http.StatusAccepted)
		w.Write([]byte(`{"feed_id":"42","path":"Holidays/holiday.mov","mime":"video/quicktime"}`))
	}))
	defer server.Close()

	uploaded, err := Upload(context.Background(), Uploading{
		Xixo: server.URL, Token: "person-token", File: file, Path: "Holidays/holiday.mov", Into: "media-2-movies",
	})
	if err != nil {
		t.Fatal(err)
	}

	if uploaded.FeedID != "42" || uploaded.Path != "Holidays/holiday.mov" {
		t.Errorf("answered %+v", uploaded)
	}

	if got.token != "Bearer person-token" || got.path != "Holidays/holiday.mov" || got.resource != "media-2-movies" ||
		got.name != "holiday.mov" || got.size != len(body) {
		t.Errorf("xixo received %+v", got)
	}
}

func TestUploadTellsAboutADuplicateAndARefusal(t *testing.T) {
	file := filepath.Join(t.TempDir(), "note.txt")
	if err := os.WriteFile(file, []byte("the same bytes"), 0o600); err != nil {
		t.Fatal(err)
	}

	answer := `{"duplicate":true,"feed_id":"7","twin":"Notes/note.txt"}`
	status := http.StatusOK
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(status)
		w.Write([]byte(answer))
	}))
	defer server.Close()

	uploaded, err := Upload(context.Background(), Uploading{Xixo: server.URL, Token: "t", File: file})
	if err != nil || !uploaded.Duplicate || uploaded.Twin != "Notes/note.txt" {
		t.Fatalf("duplicate: %+v, %v", uploaded, err)
	}

	answer, status = `{"error":"nowhere accepts a text/plain of 14 bytes"}`, http.StatusUnprocessableEntity
	if _, err := Upload(context.Background(), Uploading{Xixo: server.URL, Token: "t", File: file}); err == nil ||
		!strings.Contains(err.Error(), "nowhere accepts") {
		t.Fatalf("refusal: %v", err)
	}

	answer, status = `{"error":"expired"}`, http.StatusUnauthorized
	if _, err := Upload(context.Background(), Uploading{Xixo: server.URL, Token: "t", File: file}); err == nil ||
		!strings.Contains(err.Error(), "xixo-link login") {
		t.Fatalf("expired sign-in: %v", err)
	}
}

func TestBytesReadsAsPeopleDo(t *testing.T) {
	for n, want := range map[int64]string{512: "512 bytes", 1536: "1.5 KB", 1 << 20: "1 MB", 1288490189: "1.2 GB"} {
		if got := Bytes(n); got != want {
			t.Errorf("%d: %q, wanted %q", n, got, want)
		}
	}
}
