package link

import (
	"context"
	"encoding/base64"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/xixo/xixo/link/internal/dial"
)

const (
	verbFetch = "fetch"

	MostFetched     = 25 << 20
	MostAddress     = 8 << 10
	MostSentHeaders = 16 << 10
	MostGotHeaders  = 64 << 10
	FetchedWithin   = 40 * time.Second
	ParallelFetches = 6
	QueuedFetches   = 48
)

var (
	ErrNoInternet = errors.New("this machine fetches no web pages: its config sets internet to false")
	ErrAddress    = errors.New("a fetch names an http or https address, with no username or password in it")
	ErrHeaders    = fmt.Errorf("a fetch sends at most %d bytes of headers", MostSentHeaders)
)

var carried = map[string]bool{
	"Accept": true, "Accept-Language": true, "Cookie": true, "Origin": true, "Referer": true, "User-Agent": true,
}

type Fetch struct {
	URL     string            `json:"url"`
	Headers map[string]string `json:"headers,omitempty"`
	Limit   int64             `json:"limit,omitempty"`
}

type Fetched struct {
	Status  int                 `json:"status"`
	Headers map[string][]string `json:"headers"`
	Size    int64               `json:"size"`
}

func (a *Link) fetcher() *http.Client {
	dialing := &net.Dialer{Timeout: dial.Connect}
	if !a.PrivateAddresses {
		dialing = dial.PublicOnly()
	}

	return &http.Client{
		Transport: &http.Transport{
			Proxy:                  nil,
			DialContext:            dialing.DialContext,
			ForceAttemptHTTP2:      true,
			TLSHandshakeTimeout:    dial.Connect,
			MaxResponseHeaderBytes: MostGotHeaders,
			MaxIdleConnsPerHost:    ParallelFetches,
			IdleConnTimeout:        30 * time.Second,
		},
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
	}
}

func wantedPage(ctx context.Context, wanted Fetch) (*http.Request, error) {
	parsed, err := url.Parse(wanted.URL)
	if err != nil || len(wanted.URL) > MostAddress || parsed.Hostname() == "" || parsed.User != nil ||
		(parsed.Scheme != "http" && parsed.Scheme != "https") {
		return nil, ErrAddress
	}

	request, err := http.NewRequestWithContext(ctx, http.MethodGet, wanted.URL, nil)
	if err != nil {
		return nil, ErrAddress
	}

	size := 0
	for name, value := range wanted.Headers {
		if named := http.CanonicalHeaderKey(name); carried[named] {
			size += len(named) + len(value)
			request.Header.Set(named, value)
		}
	}

	if size > MostSentHeaders {
		return nil, ErrHeaders
	}

	return request, nil
}

func (a *Link) visit(ctx context.Context, asked *Request) {
	if !a.Internet {
		a.refuse(ctx, asked.Request, ErrNoInternet)

		return
	}

	wanted := Fetch{}
	if err := strictly(asked.Args, &wanted); err != nil {
		a.refuse(ctx, asked.Request, err)

		return
	}

	limit := wanted.Limit
	if limit <= 0 || limit > MostFetched {
		limit = MostFetched
	}

	ctx, cancel := context.WithTimeout(ctx, FetchedWithin)
	defer cancel()

	request, err := wantedPage(ctx, wanted)
	if err != nil {
		a.refuse(ctx, asked.Request, err)

		return
	}

	address := request.URL.Scheme + "://" + request.URL.Host + request.URL.EscapedPath()

	fetched, err := a.page(ctx, asked.Request, request, limit)
	if err != nil {
		a.Log.Info("could not fetch an address for xixo", "address", address, "error", unaddressed(err))
		a.refuse(context.WithoutCancel(ctx), asked.Request, unaddressed(err))

		return
	}

	a.Log.Info("fetched an address for xixo", "address", address, "status", fetched.Status, "bytes", fetched.Size)
	a.reply(ctx, asked.Request, fetched)
}

func (a *Link) page(ctx context.Context, asked string, request *http.Request, limit int64) (*Fetched, error) {
	response, err := a.web.Do(request)
	if err != nil {
		return nil, err
	}
	defer response.Body.Close()

	source := io.LimitReader(response.Body, limit+1)
	buffer := make([]byte, a.Chunk)
	sent := int64(0)

	for seq := 0; ; seq++ {
		count, err := filled(source, buffer)
		sent += int64(count)

		if sent > limit {
			return nil, fmt.Errorf("the page holds more than %d bytes", limit)
		}

		if count > 0 {
			chunk := Chunk{Request: asked, Seq: seq, Data: base64.StdEncoding.EncodeToString(buffer[:count])}
			if err := a.wire.perform(ctx, "chunk", chunk); err != nil {
				return nil, err
			}
		}

		if errors.Is(err, io.EOF) {
			return &Fetched{Status: response.StatusCode, Headers: answeredWith(response.Header), Size: sent}, nil
		}

		if err != nil {
			return nil, err
		}
	}
}

func filled(source io.Reader, buffer []byte) (int, error) {
	count := 0

	for count < len(buffer) {
		read, err := source.Read(buffer[count:])
		count += read

		if err != nil {
			return count, err
		}
	}

	return count, nil
}

var unsaid = map[string]bool{
	"Alt-Svc": true, "Connection": true, "Content-Encoding": true, "Content-Length": true, "Keep-Alive": true,
	"Proxy-Authenticate": true, "Trailer": true, "Transfer-Encoding": true, "Upgrade": true,
}

func answeredWith(headers http.Header) map[string][]string {
	held := map[string][]string{}

	for name, values := range headers {
		if !unsaid[name] {
			held[strings.ToLower(name)] = values
		}
	}

	return held
}

func unaddressed(err error) error {
	wrapped := &url.Error{}
	if errors.As(err, &wrapped) {
		err = wrapped.Err
	}

	dialed := &net.OpError{}
	if errors.Is(err, dial.ErrPrivate) && errors.As(err, &dialed) {
		return dialed.Err
	}

	return err
}
