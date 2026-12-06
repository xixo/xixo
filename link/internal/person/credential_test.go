package person

import (
	"bytes"
	"context"
	"net/url"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestGitIsHandedTheTokenForTheXixoItAsksAbout(t *testing.T) {
	xixo := newXixo(t)
	store := Store{Path: filepath.Join(t.TempDir(), "logins.json")}
	store.Save(map[string]Login{xixo.URL: {AccessToken: "person-token", RefreshToken: "refresh-1", ExpiresAt: time.Now().Add(time.Hour)}})
	host := strings.TrimPrefix(xixo.URL, "http://")

	out := &bytes.Buffer{}
	asked := "protocol=http\nhost=" + host + "\npath=git/notes.git\n\n"

	if err := store.Credential(context.Background(), xixo.Client(), "get", strings.NewReader(asked), out); err != nil {
		t.Fatal(err)
	}

	if out.String() != "username=xixo\npassword=person-token\n" {
		t.Fatalf("answered %q", out)
	}
}

func TestGitIsHandedAFreshTokenWhenTheOldOneIsEnding(t *testing.T) {
	xixo := newXixo(t)
	store := Store{Path: filepath.Join(t.TempDir(), "logins.json")}
	store.Save(map[string]Login{xixo.URL: {AccessToken: "old", RefreshToken: "refresh-1", ExpiresAt: time.Now().Add(time.Second)}})
	parsed, _ := url.Parse(xixo.URL)

	out := &bytes.Buffer{}
	asked := "protocol=http\nhost=" + parsed.Host + "\n"

	if err := store.Credential(context.Background(), xixo.Client(), "get", strings.NewReader(asked), out); err != nil {
		t.Fatal(err)
	}

	if !strings.Contains(out.String(), "password=fresh\n") || xixo.refresh != "refresh-1" {
		t.Fatalf("answered %q after refreshing with %q", out, xixo.refresh)
	}
}

func TestAnotherHostGetsNothingAndStoreOrEraseChangesNothing(t *testing.T) {
	xixo := newXixo(t)
	store := Store{Path: filepath.Join(t.TempDir(), "logins.json")}
	store.Save(map[string]Login{xixo.URL: {AccessToken: "person-token", ExpiresAt: time.Now().Add(time.Hour)}})
	parsed, _ := url.Parse(xixo.URL)

	for _, asked := range []string{"protocol=https\nhost=" + parsed.Host + "\n", "protocol=http\nhost=example.test\n"} {
		out := &bytes.Buffer{}

		if err := store.Credential(context.Background(), xixo.Client(), "get", strings.NewReader(asked), out); err != nil || out.Len() > 0 {
			t.Fatalf("answered %q with %v for %q", out, err, asked)
		}
	}

	for _, action := range []string{"store", "erase"} {
		out := &bytes.Buffer{}
		asked := "protocol=http\nhost=" + parsed.Host + "\nusername=xixo\npassword=person-token\n"

		if err := store.Credential(context.Background(), xixo.Client(), action, strings.NewReader(asked), out); err != nil || out.Len() > 0 {
			t.Fatalf("%s answered %q with %v", action, out, err)
		}
	}

	logins, _ := store.Load()
	if logins[xixo.URL].AccessToken != "person-token" {
		t.Fatalf("logins changed to %+v", logins)
	}
}
