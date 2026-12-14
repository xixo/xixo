package link

import (
	"context"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"strconv"
	"sync/atomic"
	"testing"
	"time"

	"github.com/xixo/xixo/link/internal/fake"
)

const transcribeID = "6f7a8b9c-0d1e-4f2a-9b3c-4d5e6f7a8b9c"

func TestARelayFetchesAFormXixoHoldsAndPostsItToTheTranscriptionServer(t *testing.T) {
	folder, _ := shared(t)
	finished := make(chan struct{})
	form := "--xixo\r\nContent-Disposition: form-data; name=\"file\"; filename=\"heard.wav\"\r\nContent-Type: audio/wav\r\n\r\nRIFF....WAVE\r\n--xixo--\r\n"
	heard := &atomic.Value{}

	whisper := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		body, _ := io.ReadAll(r.Body)
		heard.Store(map[string]string{"path": r.URL.Path, "type": r.Header.Get("Content-Type"), "length": r.Header.Get("Content-Length"), "body": string(body)})
		w.Header().Set("Content-Type", "application/json")
		w.Write([]byte(`{"text":"hello there","segments":[{"start":0,"text":"hello there"}]}`))
	}))
	t.Cleanup(whisper.Close)

	_, port, _ := net.SplitHostPort(whisper.Listener.Addr().String())
	number, _ := strconv.Atoi(port)

	var cable *fake.Cable

	cable = fake.NewCable(t, "link-token", "", func(socket *fake.Socket) {
		defer close(finished)

		socket.Subscribe(identifier)
		socket.Next()
		socket.Next()

		cable.Stage(transcribeID, []byte(form))
		socket.Ask(identifier, map[string]any{"request": transcribeID, "verb": "relay", "args": map[string]any{
			"port": number, "method": "POST", "path": "/v1/audio/transcriptions",
			"upload": transcribeID, "size": len(form), "content_type": "multipart/form-data; boundary=xixo", "within": 30,
		}})

		got := gather(socket, 1)
		result, _ := got.done[transcribeID]["result"].(map[string]any)
		if got.done[transcribeID]["ok"] != true || fmt.Sprint(result["status"]) != "200" {
			t.Errorf("relay answered %v", got.done[transcribeID])
		}

		if body, _ := result["body"].(string); body != `{"text":"hello there","segments":[{"start":0,"text":"hello there"}]}` {
			t.Errorf("relay body %q", body)
		}

		socket.Close()
	})

	held, dpop := linkFor(t, cable.URL, folder, time.Now().Add(time.Hour))
	held.ModelPorts = map[string]int{"whisper": number}
	cable.Thumbprint = dpop.Thumbprint()

	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	held.Session(ctx)
	<-finished

	sent, _ := heard.Load().(map[string]string)
	if sent["path"] != "/v1/audio/transcriptions" || sent["type"] != "multipart/form-data; boundary=xixo" || sent["length"] != strconv.Itoa(len(form)) || sent["body"] != form {
		t.Fatalf("the transcription server received %+v", sent)
	}
}
