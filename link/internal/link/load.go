package link

import (
	"context"
	"encoding/json"
	"net/http"
	"strconv"
	"sync"
	"time"
)

const (
	loadedFrom = "/api/ps"
	loadFrom   = "/api/generate"
	LoadWithin = 10 * time.Minute
	loadsAhead = "ollama"
)

type load struct {
	started time.Time
	done    chan struct{}
	err     error
}

type loads struct {
	lock sync.Mutex
	held map[string]*load
}

func (l *loads) look(key string) (*load, bool) {
	l.lock.Lock()
	defer l.lock.Unlock()

	held := l.held[key]
	if held == nil {
		return nil, false
	}

	if !held.finished() {
		return held, false
	}

	delete(l.held, key)

	return held, true
}

func (l *loads) start(key string, run func(context.Context) error) *load {
	l.lock.Lock()
	defer l.lock.Unlock()

	if held := l.held[key]; held != nil {
		return held
	}

	if l.held == nil {
		l.held = map[string]*load{}
	}

	held := &load{started: time.Now(), done: make(chan struct{})}
	l.held[key] = held

	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), LoadWithin)
		defer cancel()

		held.err = run(ctx)
		close(held.done)
	}()

	return held
}

func (held *load) finished() bool {
	select {
	case <-held.done:
		return true
	default:
		return false
	}
}

func (held *load) told(kind, model string) Answered {
	return Answered{Kind: kind, Model: model, Loading: true, LoadingFor: int(time.Since(held.started).Seconds())}
}

func (a *Link) ready(ctx context.Context, port int, kind, model string) (*Answered, error) {
	if kind != loadsAhead {
		return nil, nil
	}

	origin := "http://127.0.0.1:" + strconv.Itoa(port)
	key := origin + " " + model

	if held, finished := a.loads.look(key); held != nil {
		if !finished {
			told := held.told(kind, model)

			return &told, nil
		}

		if held.err != nil {
			return nil, held.err
		}

		return nil, nil
	}

	if loaded(ctx, loopback(port), origin, model) {
		return nil, nil
	}

	held := a.loads.start(key, func(ctx context.Context) error {
		return loadModel(ctx, loopbackWithin(port, LoadWithin), origin, model)
	})
	told := held.told(kind, model)

	return &told, nil
}

func loaded(ctx context.Context, client *http.Client, origin, model string) bool {
	held := struct {
		Models []struct {
			Name  string `json:"name"`
			Model string `json:"model"`
		} `json:"models"`
	}{}

	if err := exchange(ctx, client, http.MethodGet, origin+loadedFrom, nil, &held); err != nil {
		return true
	}

	for _, running := range held.Models {
		for _, name := range []string{running.Name, running.Model} {
			if name == model || name == model+":latest" {
				return true
			}
		}
	}

	return false
}

func loadModel(ctx context.Context, client *http.Client, origin, model string) error {
	body, err := json.Marshal(map[string]any{"model": model})
	if err != nil {
		return err
	}

	held := struct {
		Done bool `json:"done"`
	}{}

	return exchange(ctx, client, http.MethodPost, origin+loadFrom, body, &held)
}
