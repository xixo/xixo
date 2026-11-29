package link

import (
	"context"
	"encoding/json"
	"net"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

type loadingServer struct {
	loaded  atomic.Bool
	loads   atomic.Int32
	release chan struct{}
	refuse  bool
}

func (s *loadingServer) serve(w http.ResponseWriter, r *http.Request) {
	switch r.URL.Path {
	case "/v1/models":
		w.Write([]byte(`{"data":[{"id":"qwen3:8b"}]}`))
	case "/api/ps":
		if s.loaded.Load() {
			w.Write([]byte(`{"models":[{"name":"qwen3:8b","model":"qwen3:8b"}]}`))
		} else {
			w.Write([]byte(`{"models":[]}`))
		}
	case "/api/generate":
		s.loads.Add(1)
		if s.refuse {
			http.Error(w, `{"error":"model 'qwen3:8b' not found"}`, http.StatusNotFound)
			return
		}

		<-s.release
		s.loaded.Store(true)
		w.Write([]byte(`{"model":"qwen3:8b","done":true,"done_reason":"load"}`))
	case "/v1/chat/completions":
		if !s.loaded.Load() {
			http.Error(w, "asked before the model was loaded", http.StatusInternalServerError)
			return
		}

		json.NewEncoder(w).Encode(map[string]any{
			"model":   "qwen3:8b",
			"choices": []any{map[string]any{"message": map[string]any{"role": "assistant", "content": "four"}, "finish_reason": "stop"}},
		})
	default:
		http.NotFound(w, r)
	}
}

func loadingModelServer(t *testing.T, kind string, refuse bool) (*Link, *loadingServer) {
	t.Helper()

	held := &loadingServer{release: make(chan struct{}), refuse: refuse}
	server := httptest.NewServer(http.HandlerFunc(held.serve))
	t.Cleanup(server.Close)

	_, port, _ := net.SplitHostPort(server.Listener.Addr().String())
	number, _ := strconv.Atoi(port)

	return &Link{ModelPorts: map[string]int{kind: number}}, held
}

const asked = `{"kind":"%s","messages":[{"role":"user","content":"two and two"}]}`

func eventually(t *testing.T, what string, check func() bool) {
	t.Helper()

	deadline := time.Now().Add(5 * time.Second)
	for !check() {
		if time.Now().After(deadline) {
			t.Fatalf("%s never happened", what)
		}

		time.Sleep(10 * time.Millisecond)
	}
}

func TestAModelThatIsNotLoadedStartsLoadingAndTheAskSaysSo(t *testing.T) {
	held, server := loadingModelServer(t, "ollama", false)
	body := []byte(strings.Replace(asked, "%s", "ollama", 1))

	first, err := held.model(context.Background(), body)
	if err != nil {
		t.Fatal(err)
	}

	if said := first.(Answered); !said.Loading || said.Model != "qwen3:8b" || said.Text != "" {
		t.Fatalf("answered %+v", said)
	}

	eventually(t, "the load", func() bool { return server.loads.Load() == 1 })

	again, err := held.model(context.Background(), body)
	if err != nil {
		t.Fatal(err)
	}

	if said := again.(Answered); !said.Loading {
		t.Fatalf("answered %+v while loading", said)
	}

	close(server.release)

	eventually(t, "the answer", func() bool {
		answered, err := held.model(context.Background(), body)

		return err == nil && answered.(Answered).Text == "four"
	})

	if server.loads.Load() != 1 {
		t.Fatalf("loaded %d times", server.loads.Load())
	}

	answered, err := held.model(context.Background(), body)
	if err != nil {
		t.Fatal(err)
	}

	if said := answered.(Answered); said.Loading || said.Text != "four" {
		t.Fatalf("answered %+v once loaded", said)
	}
}

func TestAModelTheServerCannotLoadSaysWhy(t *testing.T) {
	held, server := loadingModelServer(t, "ollama", true)
	body := []byte(strings.Replace(asked, "%s", "ollama", 1))

	first, err := held.model(context.Background(), body)
	if err != nil {
		t.Fatal(err)
	}

	if said := first.(Answered); !said.Loading {
		t.Fatalf("answered %+v", said)
	}

	eventually(t, "the refusal", func() bool {
		_, err := held.model(context.Background(), body)

		return err != nil && strings.Contains(err.Error(), "not found")
	})

	again, err := held.model(context.Background(), body)
	if err != nil {
		t.Fatal(err)
	}

	if said := again.(Answered); !said.Loading {
		t.Fatalf("answered %+v after the refusal", said)
	}

	eventually(t, "a second load", func() bool { return server.loads.Load() == 2 })
}

func TestAnotherKindOfModelServerIsAskedWithoutALoadCheck(t *testing.T) {
	held, server := loadingModelServer(t, "lmstudio", false)
	server.loaded.Store(true)

	answered, err := held.model(context.Background(), []byte(strings.Replace(asked, "%s", "lmstudio", 1)))
	if err != nil {
		t.Fatal(err)
	}

	if said := answered.(Answered); said.Loading || said.Text != "four" || server.loads.Load() != 0 {
		t.Fatalf("answered %+v after %d loads", said, server.loads.Load())
	}
}
