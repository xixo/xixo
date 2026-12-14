package link

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	masks "github.com/masksrb/masks/go"
	"github.com/xixo/xixo/link/internal/extract"
	"github.com/xixo/xixo/link/internal/fake"
	"github.com/xixo/xixo/link/internal/folders"
	"github.com/xixo/xixo/link/internal/machine"
	"github.com/xixo/xixo/link/internal/parts"
)

const identifier = `{"channel":"LinkChannel"}`

func shared(t *testing.T) (string, []byte) {
	t.Helper()

	folder := t.TempDir()
	big := make([]byte, 600<<10)
	rand.Read(big)

	if err := os.WriteFile(filepath.Join(folder, "big.bin"), big, 0o644); err != nil {
		t.Fatal(err)
	}

	if err := os.WriteFile(filepath.Join(folder, "small.txt"), []byte("hi"), 0o644); err != nil {
		t.Fatal(err)
	}

	return folder, big
}

func linkFor(t *testing.T, xixo, folder string, expiry time.Time) (*Link, *masks.Key) {
	t.Helper()

	dpop, err := masks.GenerateKey()
	if err != nil {
		t.Fatal(err)
	}

	token := &masks.Token{AccessToken: "link-token", TokenType: "DPoP", Expiry: expiry}

	held := &Link{
		Xixo:    xixo,
		Version: "9.9.9",
		Folders: folders.New(folders.ReadOnly(folder)),
		Machine: &machine.Machine{
			Proc:  t.TempDir(),
			Probe: func(_ context.Context, port int) bool { return port == 11434 },
		},
		Tokens: masks.TokenSourceFunc(func(context.Context) (*masks.Token, error) { return token, nil }),
		DPoP:   dpop,
		Lend:   true,
	}

	return held, dpop
}

type replies struct {
	chunks  map[string][]byte
	seqs    map[string]int
	done    map[string]map[string]any
	started map[string]bool
}

func gather(socket *fake.Socket, want int) *replies {
	held := &replies{chunks: map[string][]byte{}, seqs: map[string]int{}, done: map[string]map[string]any{}, started: map[string]bool{}}

	for len(held.done) < want {
		command, data := socket.Next()
		if command.Command != "message" || command.Identifier != identifier {
			socket.Fail("unexpected command %+v", command)
		}

		request, _ := data["request"].(string)

		switch data["action"] {
		case "chunk":
			seq, _ := data["seq"].(json.Number).Int64()
			if int(seq) != held.seqs[request] {
				socket.Fail("chunk %d arrived out of order", seq)
			}

			held.seqs[request]++

			decoded, err := base64.StdEncoding.DecodeString(data["data"].(string))
			if err != nil {
				socket.Fail("%v", err)
			}

			if len(decoded) > ChunkSize {
				socket.Fail("a chunk holds %d bytes", len(decoded))
			}

			held.chunks[request] = append(held.chunks[request], decoded...)
		case "reply":
			held.done[request] = data
		case "started":
			held.started[request] = true
		case "health":
		default:
			socket.Fail("unexpected action %v", data["action"])
		}
	}

	return held
}

func TestASessionAnswersXixo(t *testing.T) {
	folder, big := shared(t)
	finished := make(chan struct{})

	var cable *fake.Cable
	var dpop *masks.Key
	var held *Link

	cable = fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		defer close(finished)

		socket.Subscribe(identifier)

		_, hello := socket.Next()
		if hello["action"] != "hello" || hello["version"] != "9.9.9" || hello["hostname"] == "" {
			t.Errorf("hello %v", hello)
		}

		folders, _ := hello["folders"].([]any)
		if len(folders) != 1 || folders[0] != folder {
			t.Errorf("hello folders %v", hello["folders"])
		}

		details, _ := hello["details"].(map[string]any)
		services, _ := details["services"].([]any)
		if len(services) != 1 || services[0].(map[string]any)["kind"] != "ollama" || fmt.Sprint(services[0].(map[string]any)["port"]) != "11434" || details["system"] == "" {
			t.Errorf("hello details %v", details)
		}

		_, health := socket.Next()
		if health["action"] != "health" || health["load"] == nil || health["memory"] == nil || health["disks"] == nil {
			t.Errorf("health %v", health)
		}

		socket.Send(map[string]any{"type": "ping", "message": 1})
		socket.Ask(identifier, map[string]any{"request": "r-list", "verb": "list", "args": map[string]any{"folder": folder}})
		socket.Ask(identifier, map[string]any{"request": "r-read", "verb": "read", "args": map[string]any{"folder": folder, "path": "big.bin"}})
		socket.Ask(identifier, map[string]any{"request": "r-small", "verb": "read", "args": map[string]any{"folder": folder, "path": "small.txt"}})
		socket.Ask(identifier, map[string]any{"request": "r-glimpse", "verb": "read", "args": map[string]any{"folder": folder, "path": "big.bin", "limit": 10}})
		socket.Ask(identifier, map[string]any{"request": "r-greedy", "verb": "read", "args": map[string]any{"folder": folder, "path": "big.bin", "limit": 2 << 20}})
		socket.Ask(identifier, map[string]any{"request": "r-escape", "verb": "read", "args": map[string]any{"folder": folder, "path": "../etc/passwd"}})
		socket.Ask(identifier, map[string]any{"request": "r-elsewhere", "verb": "list", "args": map[string]any{"folder": "/etc"}})
		socket.Ask(identifier, map[string]any{"request": "r-odd", "verb": "delete", "args": map[string]any{}})
		socket.Ask(identifier, map[string]any{"request": "r-health", "verb": "health", "args": map[string]any{}})
		socket.Ask(`{"channel":"Other"}`, map[string]any{"request": "r-other", "verb": "health"})

		got := gather(socket, 9)

		listed := got.done["r-list"]
		entries := listed["result"].(map[string]any)["entries"].([]any)
		if listed["ok"] != true || len(entries) != 2 || entries[0].(map[string]any)["path"] != "big.bin" {
			t.Errorf("list reply %v", listed)
		}

		if got.seqs["r-read"] != 3 || !bytes.Equal(got.chunks["r-read"], big) {
			t.Errorf("read %d chunks holding %d bytes", got.seqs["r-read"], len(got.chunks["r-read"]))
		}

		if size, _ := got.done["r-read"]["result"].(map[string]any)["size"].(json.Number).Int64(); size != int64(len(big)) {
			t.Errorf("read reply %v", got.done["r-read"])
		}

		if string(got.chunks["r-small"]) != "hi" {
			t.Errorf("small read %q", got.chunks["r-small"])
		}

		glimpsed := got.done["r-glimpse"]["result"].(map[string]any)
		size, _ := glimpsed["size"].(json.Number).Int64()
		total, _ := glimpsed["total"].(json.Number).Int64()
		if !bytes.Equal(got.chunks["r-glimpse"], big[:10]) || size != 10 || total != int64(len(big)) {
			t.Errorf("glimpse %d bytes, reply %v", len(got.chunks["r-glimpse"]), glimpsed)
		}

		if _, ok := got.chunks["r-greedy"]; ok {
			t.Errorf("a read past the glimpse limit sent bytes")
		}

		for _, refused := range []string{"r-escape", "r-elsewhere", "r-odd", "r-greedy"} {
			if got.done[refused]["ok"] != false || got.done[refused]["error"] == "" {
				t.Errorf("%s reply %v", refused, got.done[refused])
			}
		}

		if _, ok := got.chunks["r-escape"]; ok {
			t.Errorf("an escaping read sent bytes")
		}

		if got.done["r-health"]["result"].(map[string]any)["disks"] == nil {
			t.Errorf("health reply %v", got.done["r-health"])
		}

		if _, ok := got.done["r-other"]; ok {
			t.Errorf("xixo link answered another channel")
		}

		socket.Close()
	})

	held, dpop = linkFor(t, cable.URL, folder, time.Now().Add(time.Hour))
	cable.Thumbprint = dpop.Thumbprint()

	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	if err := held.Session(ctx); err == nil {
		t.Fatal("a closed socket ends the session with an error")
	}

	<-finished

	if len(cable.Proofs()) != 1 {
		t.Fatalf("proofs %v", cable.Proofs())
	}
}

func TestDialRetriesWithTheNonceXixoAsksFor(t *testing.T) {
	folder, _ := shared(t)

	cable := fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		socket.Subscribe(identifier)
		socket.Next()
		socket.Next()
		socket.Close()
	})
	cable.Nonce = "n-1"

	held, dpop := linkFor(t, cable.URL, folder, time.Now().Add(time.Hour))
	cable.Thumbprint = dpop.Thumbprint()

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	held.Session(ctx)

	if cable.Refused() != 1 || len(cable.Proofs()) != 1 || cable.Proofs()[0].Nonce != "n-1" {
		t.Fatalf("refused %d proofs %v", cable.Refused(), cable.Proofs())
	}
}

func TestARejectedSubscriptionEndsTheSession(t *testing.T) {
	folder, _ := shared(t)

	cable := fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		socket.Send(map[string]string{"type": "welcome"})
		socket.Next()
		socket.Send(map[string]string{"type": "reject_subscription", "identifier": identifier})
	})

	held, dpop := linkFor(t, cable.URL, folder, time.Now().Add(time.Hour))
	cable.Thumbprint = dpop.Thumbprint()

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	if err := held.Session(ctx); err == nil || err.Error() != "xixo refused the subscription" {
		t.Fatalf("session ended with %v", err)
	}
}

func TestASessionEndsCleanlyBeforeItsTokenExpires(t *testing.T) {
	folder, _ := shared(t)
	release := make(chan struct{})

	cable := fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		socket.Subscribe(identifier)
		socket.Next()
		socket.Next()
		<-release
	})
	defer close(release)

	held, dpop := linkFor(t, cable.URL, folder, time.Now().Add(4*time.Second))
	cable.Thumbprint = dpop.Thumbprint()
	held.Quiet = time.Minute

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	started := time.Now()

	if err := held.Session(ctx); err != nil {
		t.Fatalf("an expiring token ends the session cleanly, got %v", err)
	}

	if time.Since(started) > 5*time.Second {
		t.Fatalf("the session lasted %v", time.Since(started))
	}
}

func TestWorkInFlightOutlivesItsConnectionAndAnswersOnTheNext(t *testing.T) {
	folder, _ := shared(t)
	var connections atomic.Int32
	second := make(chan struct{})
	release := make(chan struct{})
	answered := make(chan map[string]any, 1)

	cable := fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		socket.Subscribe(identifier)
		socket.Next()
		socket.Next()

		if connections.Add(1) == 1 {
			socket.Ask(identifier, map[string]any{"request": "slow", "verb": "extract", "args": map[string]any{
				"source": map[string]any{"folder": folder, "path": "small.txt"}, "mime": "text/plain",
			}})
			socket.Ask(identifier, map[string]any{"request": "slow", "verb": "extract", "args": map[string]any{
				"source": map[string]any{"folder": folder, "path": "small.txt"}, "mime": "text/plain",
			}})

			for {
				if _, err := socket.Read(); err != nil {
					return
				}
			}
		}

		close(second)

		for {
			command, data := socket.Next()
			if command.Command == "message" && data["action"] == "reply" {
				answered <- data

				return
			}
		}
	})

	held, dpop := linkFor(t, cable.URL, folder, time.Now().Add(4*time.Second))
	cable.Thumbprint = dpop.Thumbprint()
	held.Quiet = time.Minute
	held.Work = t.TempDir()

	var ran atomic.Int32

	held.Extract = func(ctx context.Context, _ extract.Input) (*extract.Output, error) {
		ran.Add(1)

		select {
		case <-release:
		case <-ctx.Done():
			return nil, ctx.Err()
		}

		return &extract.Output{Extractor: "text"}, nil
	}

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	go held.Run(ctx)

	select {
	case <-second:
	case <-ctx.Done():
		t.Fatal("xixo link did not open its next connection before the token expired")
	}

	close(release)

	select {
	case reply := <-answered:
		if reply["request"] != "slow" || reply["ok"] != true {
			t.Fatalf("the work in flight was answered with %v", reply)
		}
	case <-ctx.Done():
		t.Fatal("the work in flight was cut off by the handover")
	}

	if ran.Load() != 1 {
		t.Fatalf("a request asked twice ran %d times", ran.Load())
	}
}

func TestEachConnectionAsksMasksForAFreshToken(t *testing.T) {
	folder, _ := shared(t)
	var connections atomic.Int32
	third := make(chan struct{})

	cable := fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		socket.Subscribe(identifier)
		socket.Next()
		socket.Next()

		if connections.Add(1) == 3 {
			close(third)
		}

		for {
			if _, err := socket.Read(); err != nil {
				return
			}
		}
	})

	held, dpop := linkFor(t, cable.URL, folder, time.Now())
	cable.Thumbprint = dpop.Thumbprint()
	held.Quiet = time.Minute

	var asked atomic.Int32

	held.Tokens = masks.TokenSourceFunc(func(context.Context) (*masks.Token, error) {
		asked.Add(1)

		return &masks.Token{AccessToken: "link-token", TokenType: "DPoP", Expiry: time.Now().Add(2 * time.Second)}, nil
	})

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	go held.Run(ctx)

	select {
	case <-third:
	case <-ctx.Done():
		t.Fatal("xixo link did not keep rolling over")
	}

	if asked.Load() < 3 {
		t.Fatalf("three connections asked masks for %d tokens", asked.Load())
	}
}

func TestAFullQueueAnswersBusy(t *testing.T) {
	folder, _ := shared(t)
	release := make(chan struct{})
	finished := make(chan struct{})

	cable := fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		defer close(finished)

		socket.Subscribe(identifier)
		socket.Next()
		socket.Next()

		for _, id := range []string{"one", "two", "three"} {
			socket.Ask(identifier, map[string]any{"request": id, "verb": "extract", "args": map[string]any{
				"source": map[string]any{"folder": folder, "path": "small.txt"}, "mime": "text/plain",
			}})
		}

		if data := gather(socket, 1).done["three"]; data == nil || data["ok"] != false || !strings.Contains(data["error"].(string), "busy") {
			t.Errorf("the request past the queue was answered %v", data)
		}

		close(release)
		gather(socket, 2)
		socket.Close()
	})

	held, dpop := linkFor(t, cable.URL, folder, time.Now().Add(time.Hour))
	cable.Thumbprint = dpop.Thumbprint()
	held.Heavy = 1
	held.Backlog = 1
	held.Work = t.TempDir()
	held.Extract = func(ctx context.Context, _ extract.Input) (*extract.Output, error) {
		<-release

		return &extract.Output{Extractor: "text"}, nil
	}

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	held.Session(ctx)
	<-finished
}

func TestRunReconnects(t *testing.T) {
	folder, _ := shared(t)
	var connections atomic.Int32
	again := make(chan struct{})

	cable := fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		socket.Subscribe(identifier)
		socket.Next()
		socket.Next()

		if connections.Add(1) == 2 {
			close(again)
		}

		socket.Close()
	})

	held, dpop := linkFor(t, cable.URL, folder, time.Now().Add(time.Hour))
	cable.Thumbprint = dpop.Thumbprint()

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	go held.Run(ctx)

	select {
	case <-again:
	case <-ctx.Done():
		t.Fatal("xixo link did not reconnect")
	}
}

func TestAnUnenrolledMachineStopsForGood(t *testing.T) {
	held, _ := linkFor(t, "http://127.0.0.1:1", t.TempDir(), time.Now().Add(time.Hour))
	asked := 0
	held.Tokens = masks.TokenSourceFunc(func(context.Context) (*masks.Token, error) {
		asked++

		return nil, &masks.Error{Code: "invalid_client", Description: "no client is registered with that client_id"}
	})

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	err := held.Run(ctx)
	if !errors.Is(err, ErrRevoked) {
		t.Fatalf("got %v, want ErrRevoked", err)
	}

	if asked != 1 {
		t.Fatalf("asked masks %d times, want once", asked)
	}
}

func TestAnotherRefusalKeepsTrying(t *testing.T) {
	held, _ := linkFor(t, "http://127.0.0.1:1", t.TempDir(), time.Now().Add(time.Hour))
	held.Tokens = masks.TokenSourceFunc(func(context.Context) (*masks.Token, error) {
		return nil, &masks.Error{Code: "server_error"}
	})

	ctx, cancel := context.WithTimeout(context.Background(), 1500*time.Millisecond)
	defer cancel()

	if err := held.Run(ctx); !errors.Is(err, context.DeadlineExceeded) {
		t.Fatalf("got %v, want xixo link still retrying when its context ended", err)
	}
}

func TestARefusedAssertionKeepsTrying(t *testing.T) {
	held, _ := linkFor(t, "http://127.0.0.1:1", t.TempDir(), time.Now().Add(time.Hour))
	var asked atomic.Int32
	held.Tokens = masks.TokenSourceFunc(func(context.Context) (*masks.Token, error) {
		asked.Add(1)

		return nil, &masks.Error{Code: "invalid_client", Description: "token has invalid claims: token used before issued"}
	})

	ctx, cancel := context.WithTimeout(context.Background(), 2500*time.Millisecond)
	defer cancel()

	if err := held.Run(ctx); !errors.Is(err, context.DeadlineExceeded) {
		t.Fatalf("got %v, want xixo link still retrying when its context ended", err)
	}

	if asked.Load() < 2 {
		t.Fatalf("asked masks %d times", asked.Load())
	}
}

func TestXixoKnowingNoMachineForTheClientStopsTheLink(t *testing.T) {
	folder, _ := shared(t)

	cable := fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		socket.Send(map[string]any{"type": "disconnect", "reason": "unknown_machine", "reconnect": false})
		socket.Read()
	})

	held, dpop := linkFor(t, cable.URL, folder, time.Now().Add(time.Hour))
	cable.Thumbprint = dpop.Thumbprint()

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	if err := held.Run(ctx); !errors.Is(err, ErrRevoked) {
		t.Fatalf("got %v, want ErrRevoked", err)
	}
}

func TestXixoClosingAtExpiryIsRetried(t *testing.T) {
	folder, _ := shared(t)
	var connections atomic.Int32
	again := make(chan struct{})

	cable := fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		socket.Subscribe(identifier)
		socket.Next()
		socket.Next()

		if connections.Add(1) == 2 {
			close(again)
		}

		socket.Send(map[string]any{"type": "disconnect", "reason": "unauthorized", "reconnect": true})
		socket.Read()
	})

	held, dpop := linkFor(t, cable.URL, folder, time.Now().Add(time.Hour))
	cable.Thumbprint = dpop.Thumbprint()

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	go held.Run(ctx)

	select {
	case <-again:
	case <-ctx.Done():
		t.Fatal("xixo link did not reconnect")
	}
}

func TestAMachineThatDoesNotLendRefusesReads(t *testing.T) {
	folder, _ := shared(t)
	finished := make(chan struct{})

	cable := fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		defer close(finished)

		socket.Subscribe(identifier)

		_, hello := socket.Next()
		if hello["lend"] != false {
			t.Errorf("hello %v", hello)
		}

		socket.Next()
		socket.Ask(identifier, map[string]any{"request": "r-read", "verb": "read", "args": map[string]any{"folder": folder, "path": "small.txt"}})
		socket.Ask(identifier, map[string]any{"request": "r-glimpse", "verb": "read", "args": map[string]any{"folder": folder, "path": "small.txt", "limit": 1}})
		socket.Ask(identifier, map[string]any{"request": "r-hash", "verb": "hash", "args": map[string]any{"folder": folder, "path": "small.txt"}})
		socket.Ask(identifier, map[string]any{"request": "r-list", "verb": "list", "args": map[string]any{"folder": folder}})

		got := gather(socket, 4)

		for _, refused := range []string{"r-read", "r-glimpse"} {
			if got.done[refused]["ok"] != false || !strings.Contains(got.done[refused]["error"].(string), "lend") {
				t.Errorf("%s reply %v", refused, got.done[refused])
			}

			if _, ok := got.chunks[refused]; ok {
				t.Errorf("%s sent bytes", refused)
			}
		}

		for _, answered := range []string{"r-hash", "r-list"} {
			if got.done[answered]["ok"] != true {
				t.Errorf("%s reply %v", answered, got.done[answered])
			}
		}

		socket.Close()
	})

	held, dpop := linkFor(t, cable.URL, folder, time.Now().Add(time.Hour))
	cable.Thumbprint = dpop.Thumbprint()
	held.Lend = false

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	held.Session(ctx)
	<-finished
}

func TestXixoRefusingEveryConnectionKeepsTheLinkTrying(t *testing.T) {
	folder, _ := shared(t)
	var connections atomic.Int32

	cable := fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		connections.Add(1)
		socket.Send(map[string]any{"type": "disconnect", "reason": "unauthorized", "reconnect": false})
		socket.Read()
	})

	held, dpop := linkFor(t, cable.URL, folder, time.Now().Add(time.Hour))
	cable.Thumbprint = dpop.Thumbprint()

	ctx, cancel := context.WithTimeout(context.Background(), 2500*time.Millisecond)
	defer cancel()

	if err := held.Run(ctx); !errors.Is(err, context.DeadlineExceeded) {
		t.Fatalf("got %v, want xixo link still retrying when its context ended", err)
	}

	if connections.Load() < 2 {
		t.Fatalf("connected %d times, want xixo link to keep trying", connections.Load())
	}
}

func TestAPartsMessageWritesTheWantedFileAndHealthReportsThePart(t *testing.T) {
	folder, _ := shared(t)
	finished := make(chan struct{})
	dir := t.TempDir()

	cable := fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		defer close(finished)

		socket.Subscribe(identifier)
		socket.Next()
		socket.Next()

		socket.Ask(identifier, map[string]any{"parts": map[string]any{"models": map[string]any{"port": 11440, "models": []string{"nomic-embed-text"}, "context": 32768, "keep_alive": "30m"}}})
		socket.Ask(identifier, map[string]any{"request": "h-1", "verb": "health", "args": map[string]any{}})
		got := gather(socket, 1)

		result, _ := got.done["h-1"]["result"].(map[string]any)
		held, _ := result["parts"].([]any)
		if len(held) != 1 || held[0].(map[string]any)["name"] != "models" || held[0].(map[string]any)["state"] != "missing" {
			t.Errorf("health parts %v", result["parts"])
		}

		socket.Ask(identifier, map[string]any{"parts": map[string]any{}})
		socket.Ask(identifier, map[string]any{"request": "h-2", "verb": "health", "args": map[string]any{}})
		got = gather(socket, 1)

		result, _ = got.done["h-2"]["result"].(map[string]any)
		if held, _ := result["parts"].([]any); len(held) != 0 {
			t.Errorf("health parts after unwanting %v", result["parts"])
		}

		socket.Close()
	})

	held, dpop := linkFor(t, cable.URL, folder, time.Now().Add(time.Hour))
	held.Parts = &parts.Keeper{Dir: dir, Allowed: parts.Known(), Status: func(name string) string { return filepath.Join(dir, name+".status.json") }}
	cable.Thumbprint = dpop.Thumbprint()

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	held.Session(ctx)
	<-finished

	if _, err := os.Stat(filepath.Join(dir, "models")); err == nil {
		t.Fatal("the wanted file stayed after xixo stopped wanting the part")
	}
}
