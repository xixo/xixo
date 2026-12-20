package link

import (
	"bytes"
	"context"
	"fmt"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/xixo/xixo/link/internal/fake"
)

func fetching(t *testing.T, set func(*Link), urls map[string]map[string]any) (map[string]map[string]any, map[string]string, string) {
	t.Helper()

	finished := make(chan struct{})
	done := map[string]map[string]any{}
	sent := map[string]string{}
	said := &bytes.Buffer{}

	cable := fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		defer close(finished)

		socket.Subscribe(identifier)
		socket.Next()
		socket.Next()

		for name, args := range urls {
			socket.Ask(identifier, map[string]any{"request": name, "verb": "fetch", "args": args})
		}

		got := gather(socket, len(urls))
		for name, reply := range got.done {
			done[name] = reply
		}
		for name, chunk := range got.chunks {
			sent[name] = string(chunk)
		}

		socket.Close()
	})

	folder, _ := shared(t)
	held, dpop := linkFor(t, cable.URL, folder, time.Now().Add(time.Hour))
	held.Log = slog.New(slog.NewTextHandler(said, nil))
	cable.Thumbprint = dpop.Thumbprint()
	set(held)

	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	held.Session(ctx)
	<-finished

	return done, sent, said.String()
}

func TestAMachineFetchesAPageForXixo(t *testing.T) {
	page := strings.Repeat("a page ", 100000)
	site := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/moved":
			http.Redirect(w, r, "/page", http.StatusFound)
		case "/headers":
			w.Write([]byte(r.Header.Get("User-Agent") + "|" + r.Header.Get("Authorization") + "|" + r.Method))
		default:
			w.Header().Set("Content-Type", "text/html")
			w.Write([]byte(page))
		}
	}))
	defer site.Close()

	done, sent, log := fetching(t, func(a *Link) { a.Internet, a.PrivateAddresses = true, true }, map[string]map[string]any{
		"page":    {"url": site.URL + "/page?token=secret"},
		"moved":   {"url": site.URL + "/moved"},
		"headers": {"url": site.URL + "/headers", "headers": map[string]any{"User-Agent": "xixo", "Authorization": "Bearer x"}},
		"big":     {"url": site.URL + "/page", "limit": 10},
		"file":    {"url": "file:///etc/passwd"},
		"user":    {"url": "http://a:b@example.com/"},
	})

	result, _ := done["page"]["result"].(map[string]any)
	if done["page"]["ok"] != true || fmt.Sprintf("%v %v", result["status"], result["size"]) != fmt.Sprintf("200 %d", len(page)) || sent["page"] != page {
		t.Errorf("the page answered %v, %d bytes", done["page"], len(sent["page"]))
	}

	moved, _ := done["moved"]["result"].(map[string]any)
	headers, _ := moved["headers"].(map[string]any)
	if fmt.Sprint(moved["status"]) != "302" || headers["location"] == nil {
		t.Errorf("a redirect answered %v", done["moved"])
	}

	if sent["headers"] != "xixo||GET" {
		t.Errorf("the site heard %q", sent["headers"])
	}

	for _, refused := range []string{"big", "file", "user"} {
		if done[refused]["ok"] != false {
			t.Errorf("%s was answered: %v", refused, done[refused])
		}
	}

	if !strings.Contains(log, site.URL+"/page") || strings.Contains(log, "secret") {
		t.Errorf("the log said %s", log)
	}
}

func TestAMachineRefusesPrivateAddressesAndHonorsItsConfig(t *testing.T) {
	site := httptest.NewServer(http.HandlerFunc(func(http.ResponseWriter, *http.Request) { t.Error("the site was reached") }))
	defer site.Close()

	done, _, _ := fetching(t, func(a *Link) { a.Internet = true }, map[string]map[string]any{"page": {"url": site.URL}})
	if said, _ := done["page"]["error"].(string); !strings.HasPrefix(said, "127.0.0.1 is a private address") {
		t.Errorf("a private address answered %v", done["page"])
	}

	done, _, _ = fetching(t, func(a *Link) { a.PrivateAddresses = true }, map[string]map[string]any{"page": {"url": site.URL}})
	if said, _ := done["page"]["error"].(string); said != ErrNoInternet.Error() {
		t.Errorf("a machine without internet answered %v", done["page"])
	}
}
