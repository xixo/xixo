package link

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"log/slog"
	"math/rand/v2"
	"net/http"
	"os"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	masks "github.com/masksrb/masks/go"
	"github.com/xixo/xixo/link/internal/asking"
	"github.com/xixo/xixo/link/internal/cable"
	"github.com/xixo/xixo/link/internal/digests"
	"github.com/xixo/xixo/link/internal/extract"
	"github.com/xixo/xixo/link/internal/folders"
	"github.com/xixo/xixo/link/internal/machine"
	"github.com/xixo/xixo/link/internal/parts"
	"github.com/xixo/xixo/link/internal/update"
	"github.com/xixo/xixo/link/internal/watch"
)

const (
	Channel   = "LinkChannel"
	ChunkSize = 256 << 10
	Grace     = 5 * time.Second
)

var (
	ErrRevoked = errors.New("this machine was unenrolled, so xixo link stops")
	ErrBusy    = errors.New("xixo link is busy with as much work as it queues; ask again later")
	ErrNotLent = errors.New("this machine does not lend its files' bytes: its config sets lend to false")
	ErrMoving  = errors.New("the file changed while xixo link read it, so xixo link named no SHA-256; ask again once it settles")
	ErrDropped = errors.New("xixo stopped waiting for this request")
	ErrLate    = errors.New("the request's deadline passed")
)

const unknownClient = "no client is registered with that client_id"

type Link struct {
	Xixo         string
	Version      string
	Folders      *folders.Folders
	Kept         []string
	Trouble      func() []string
	Machine      *machine.Machine
	Tokens       masks.TokenSource
	DPoP         *masks.Key
	Log          *slog.Logger
	Every        time.Duration
	Quiet        time.Duration
	Drain        time.Duration
	Grace        time.Duration
	Parallel     int
	Queue        int
	Heavy        int
	Backlog      int
	Chunk        int
	Work         string
	Repositories string
	Runner       extract.Runner
	Git          *extract.Limited
	GitProgram   string
	Digests      *digests.Cache
	Extract      func(context.Context, extract.Input) (*extract.Output, error)

	Lend             bool
	Internet         bool
	PrivateAddresses bool
	Notices          []string
	ModelPorts       map[string]int
	Unwatched        bool
	Parts            *parts.Keeper
	Asking           *asking.Keeper
	loads            loads

	Updates  Updater
	Identity update.Self

	once     sync.Once
	watching *watch.Watcher
	wire     wire
	recent   recent
	work     sync.WaitGroup
	quick    lane
	slow     lane
	fetches  lane
	web      *http.Client
	requests requests
}

type lane struct {
	slots   chan struct{}
	pending chan struct{}
}

type Request struct {
	Request string          `json:"request"`
	Verb    string          `json:"verb"`
	Args    json.RawMessage `json:"args"`
	Within  float64         `json:"within,omitempty"`
}

type Reply struct {
	Request string `json:"request"`
	OK      bool   `json:"ok"`
	Result  any    `json:"result,omitempty"`
	Error   string `json:"error,omitempty"`
}

type Begun struct {
	Request string `json:"request"`
}

type Chunk struct {
	Request string `json:"request"`
	Of      string `json:"of,omitempty"`
	Seq     int    `json:"seq"`
	Data    string `json:"data"`
}

type Read struct {
	Folder string `json:"folder"`
	Path   string `json:"path"`
	Limit  int64  `json:"limit,omitempty"`
	Offset int64  `json:"offset,omitempty"`
	Length int64  `json:"length,omitempty"`
}

type Hashed struct {
	Digest
	File string `json:"file,omitempty"`
}

type Ranged struct {
	Size   int64 `json:"size"`
	Offset int64 `json:"offset"`
	Total  int64 `json:"total"`
}

type Glimpse struct {
	Size  int64 `json:"size"`
	Total int64 `json:"total"`
}

const mostGlimpsed = 1 << 20

type Size struct {
	Size int64 `json:"size"`
}

func (a *Link) settle() {
	if a.Every == 0 {
		a.Every = time.Minute
	}

	if a.Quiet == 0 {
		a.Quiet = 30 * time.Second
	}

	if a.Drain == 0 {
		a.Drain = 2 * time.Minute
	}

	if a.Grace == 0 {
		a.Grace = Grace
	}

	if a.Parallel == 0 {
		a.Parallel = 4
	}

	if a.Chunk == 0 {
		a.Chunk = ChunkSize
	}

	if a.Log == nil {
		a.Log = slog.New(slog.DiscardHandler)
	}

	if a.Machine == nil {
		a.Machine = machine.New()
	}

	if a.Work == "" {
		a.Work = os.TempDir()
	}

	if a.Runner == nil {
		a.Runner = extract.Limited{}
	}

	if a.Extract == nil {
		a.Extract = extract.Run
	}

	if a.Queue == 0 {
		a.Queue = 64
	}

	if a.Heavy == 0 {
		a.Heavy = 2
	}

	if a.Backlog == 0 {
		a.Backlog = 16
	}

	a.once.Do(func() {
		a.quick = lane{slots: make(chan struct{}, a.Parallel), pending: make(chan struct{}, a.Parallel+a.Queue)}
		a.fetches = lane{slots: make(chan struct{}, ParallelFetches), pending: make(chan struct{}, ParallelFetches+QueuedFetches)}
		a.web = a.fetcher()
		a.slow = lane{slots: make(chan struct{}, a.Heavy), pending: make(chan struct{}, a.Heavy+a.Backlog)}
	})
}

func (a *Link) Run(ctx context.Context) error {
	a.settle()
	defer a.finish()
	defer a.finishAsking()

	ctx, cancel := context.WithCancel(ctx)
	defer cancel()

	if a.Digests != nil {
		a.work.Go(func() { a.keepDigests(ctx) })
	}

	if !a.Unwatched {
		watching, unwatch := context.WithCancel(ctx)
		defer unwatch()

		a.watch(watching)
	}

	var held *session

	drop := func() {
		if held != nil {
			held.end()
			held = nil
		}

		a.wire.swap(nil, nil)
	}
	defer drop()

	wait := time.Second

	for {
		started := time.Now()
		next, err := a.open(ctx)

		if err == nil {
			a.wire.swap(next.conn, next.token)

			if held != nil {
				held.end()
			}

			held = next
			held.listen(ctx)

			var rolled bool
			rolled, err = held.serve(ctx)

			if rolled {
				wait = time.Second

				continue
			}

			drop()
		} else if held != nil && held.ended() {
			drop()
		}

		if ctx.Err() != nil {
			return ctx.Err()
		}

		closed := &cable.Disconnected{}
		if errors.As(err, &closed) && closed.Withdrawn() {
			err = fmt.Errorf("%w: xixo has no machine enrolled as this client", ErrRevoked)
		}

		if errors.Is(err, ErrRevoked) {
			a.Log.Error("stopping for good", "error", err)

			return err
		}

		if time.Since(started) > time.Minute {
			wait = time.Second
		}

		pause := wait/2 + rand.N(wait/2+1)
		a.Log.Warn("the connection to xixo ended", "error", err, "retry", pause.Round(time.Millisecond))

		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-time.After(pause):
		}

		wait = min(wait*2, time.Minute)
	}
}

func (a *Link) finish() {
	done := make(chan struct{})

	go func() {
		a.work.Wait()
		close(done)
	}()

	timer := time.NewTimer(a.Grace)
	defer timer.Stop()

	select {
	case <-done:
	case <-timer.C:
		a.Log.Warn("xixo link stops with work still running, since the work did not end within the grace period", "grace", a.Grace)
	}

	a.saveDigests()
}

func (a *Link) keepDigests(ctx context.Context) {
	ticker := time.NewTicker(a.Every)
	defer ticker.Stop()

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			a.saveDigests()
		}
	}
}

func (a *Link) saveDigests() {
	if a.Digests == nil {
		return
	}

	if err := a.Digests.Save(); err != nil {
		a.Log.Warn("the digests xixo link remembers were not saved, so it hashes those files again after a restart", "error", err)
	}
}

func (a *Link) Session(ctx context.Context) error {
	a.settle()

	held, err := a.open(ctx)
	if err != nil {
		return err
	}

	a.wire.swap(held.conn, held.token)
	held.listen(ctx)

	_, err = held.serve(ctx)

	held.end()
	a.work.Wait()
	a.wire.swap(nil, nil)

	return err
}

func refused(err error) error {
	held := &masks.Error{}

	if errors.As(err, &held) && held.Code == "invalid_client" && strings.Contains(held.Description, unknownClient) {
		return fmt.Errorf("%w: %w", ErrRevoked, err)
	}

	if masks.HasCode(err, "invalid_client") {
		return fmt.Errorf("masks refused this machine's client assertion, which a wrong clock also causes: %w", err)
	}

	return fmt.Errorf("masks gave no token: %w", err)
}

type session struct {
	*Link
	conn      *cable.Conn
	token     *masks.Token
	listening context.Context
	stop      context.CancelCauseFunc
	offered   *asking.Offer
}

func (a *Link) open(ctx context.Context) (*session, error) {
	token, err := a.Tokens.Token(ctx)
	if err != nil {
		return nil, refused(err)
	}

	conn, err := cable.Dial(ctx, a.Xixo, token, a.DPoP, Channel)
	if err != nil {
		return nil, err
	}

	if err := conn.Subscribe(ctx, 15*time.Second); err != nil {
		conn.Close()

		return nil, err
	}

	held := &session{Link: a, conn: conn, token: token}

	if err := held.greet(ctx); err != nil {
		conn.Close()

		return nil, err
	}

	a.Log.Info("connected to xixo", "xixo", a.Xixo)
	a.connected()

	return held, nil
}

func (s *session) greet(ctx context.Context) error {
	hello := s.Machine.Hello(ctx, s.Version, s.Folders.Names(), extract.AvailableTo(s.Runner))
	hello.Warnings = s.warnings()
	hello.Writable = s.Folders.Writable()
	hello.Kept = s.Kept
	hello.Lend = s.Lend
	hello.Internet = s.Internet
	hello.Starts = true
	hello.Cuts = Cuts(s.Runner)
	hello.Converts = Converts(ctx, s.Runner, s.Work)
	hello.Sizes = hello.Converts
	hello.Moments = true
	hello.Asks = s.offer()
	s.offered = hello.Asks

	if err := s.conn.Perform(ctx, "hello", s.greeting(hello)); err != nil {
		return err
	}

	return s.conn.Perform(ctx, "health", s.health())
}

func (s *session) listen(ctx context.Context) {
	s.listening, s.stop = context.WithCancelCause(ctx)

	go func() {
		for {
			read, stop := context.WithTimeout(s.listening, s.Quiet)
			frame, err := s.conn.Receive(read)
			stop()

			if err != nil {
				s.stop(err)

				return
			}

			if frame.Identifier != s.conn.Identifier() || len(frame.Message) == 0 {
				continue
			}

			told := struct {
				Update   *update.Target            `json:"update"`
				RollBack *update.Target            `json:"roll_back"`
				Share    *update.Share             `json:"share"`
				Parts    map[string]parts.Settings `json:"parts"`
				Cancel   string                    `json:"cancel"`
				Ask      *asking.Asked             `json:"ask"`
			}{}
			if json.Unmarshal(frame.Message, &told) == nil && told.Update != nil {
				s.updateTo(ctx, *told.Update)

				continue
			}

			if told.RollBack != nil {
				s.rollBackTo(ctx, *told.RollBack)

				continue
			}

			if told.Share != nil {
				s.shareTo(ctx, *told.Share)

				continue
			}

			if told.Parts != nil {
				if s.Parts != nil {
					s.Parts.Apply(ctx, told.Parts)
				}

				continue
			}

			if told.Ask != nil {
				if s.Asking != nil {
					s.Asking.Take(ctx, *told.Ask)
				}

				continue
			}

			if told.Cancel != "" {
				s.requests.drop(told.Cancel)

				continue
			}

			asked := &Request{}
			if json.Unmarshal(frame.Message, asked) != nil || asked.Request == "" {
				continue
			}

			s.take(ctx, asked)
		}
	}()
}

func (s *session) ended() bool {
	return s.listening != nil && s.listening.Err() != nil
}

func (s *session) end() {
	if s.stop != nil {
		s.stop(nil)
	}

	s.conn.Close()
}

func (a *Link) rollover(expiry time.Time) time.Duration {
	left := time.Until(expiry)

	return max(left-min(a.Drain, left/2), time.Second)
}

func (s *session) serve(ctx context.Context) (bool, error) {
	ticker := time.NewTicker(s.Every)
	defer ticker.Stop()

	offers := time.NewTicker(offersEvery)
	defer offers.Stop()

	var expiring <-chan time.Time

	if !s.token.Expiry.IsZero() {
		timer := time.NewTimer(s.rollover(s.token.Expiry))
		defer timer.Stop()
		expiring = timer.C
	}

	for {
		select {
		case <-ctx.Done():
			return false, ctx.Err()
		case <-s.listening.Done():
			return false, context.Cause(s.listening)
		case <-ticker.C:
			if err := s.conn.Perform(ctx, "health", s.health()); err != nil {
				return false, err
			}
		case <-offers.C:
			if !sameOffer(s.offered, s.offer()) {
				if err := s.greet(ctx); err != nil {
					return false, err
				}
			}
		case <-expiring:
			return true, nil
		}
	}
}

func (a *Link) take(ctx context.Context, asked *Request) {
	if !a.recent.fresh(asked.Request) {
		return
	}

	held := a.laneFor(asked.Verb)

	select {
	case held.pending <- struct{}{}:
	default:
		busy, cancel := context.WithTimeout(ctx, 5*time.Second)
		a.refuse(busy, asked.Request, ErrBusy)
		cancel()

		return
	}

	work, done := a.requests.start(ctx, asked)

	a.work.Add(1)

	go func() {
		defer a.work.Done()
		defer func() { <-held.pending }()
		defer done()
		defer a.left(ctx, work, asked)

		select {
		case held.slots <- struct{}{}:
		case <-work.Done():
			a.gaveUp(ctx, work, asked, "before it started")

			return
		}
		defer func() { <-held.slots }()

		if work.Err() != nil {
			a.gaveUp(ctx, work, asked, "before it started")

			return
		}

		if slow[asked.Verb] {
			a.started(ctx, asked)
		}

		a.answer(work, asked)

		if work.Err() != nil {
			a.gaveUp(ctx, work, asked, "while it ran")
		}
	}()
}

const told = 5 * time.Second

func (a *Link) started(ctx context.Context, asked *Request) {
	soon, cancel := context.WithTimeout(ctx, told)
	defer cancel()

	if err := a.wire.perform(soon, "started", Begun{Request: asked.Request}); err != nil {
		a.Log.Warn("a start did not reach xixo", "request", asked.Request, "error", err)
	}
}

func (a *Link) left(ctx, work context.Context, asked *Request) {
	failed := recover()
	if failed != nil {
		a.Log.Error("a request failed inside xixo link", "request", asked.Request, "verb", asked.Verb, "panic", failed)
	}

	cause := context.Cause(work)
	if ctx.Err() != nil || errors.Is(cause, ErrDropped) || a.requests.replied(asked.Request) {
		return
	}

	var why error

	switch {
	case failed != nil:
		why = fmt.Errorf("xixo link failed while it ran %s: %v", asked.Verb, failed)
	case cause != nil:
		why = fmt.Errorf("xixo link stopped %s: %w", asked.Verb, cause)
	default:
		why = fmt.Errorf("xixo link ran %s and said nothing", asked.Verb)
	}

	soon, cancel := context.WithTimeout(ctx, told)
	defer cancel()

	a.refuse(soon, asked.Request, why)
}

func (a *Link) laneFor(verb string) lane {
	if slow[verb] {
		return a.slow
	}

	if verb == verbFetch {
		return a.fetches
	}

	return a.quick
}

var slow = map[string]bool{verbExtract: true, verbDerive: true, verbExamine: true}

const mostWithin = 24 * time.Hour

func (a *Link) gaveUp(ctx context.Context, work context.Context, asked *Request, when string) {
	if ctx.Err() != nil {
		return
	}

	a.Log.Info("xixo link stopped a request "+when, "request", asked.Request, "verb", asked.Verb, "reason", context.Cause(work))
}

type requests struct {
	lock sync.Mutex
	held map[string]*tracked
}

type tracked struct {
	cancel   context.CancelCauseFunc
	answered atomic.Bool
}

func (o *requests) answered(request string) bool {
	held := o.tracking(request)
	if held == nil {
		return true
	}

	return !held.answered.Swap(true)
}

func (o *requests) replied(request string) bool {
	held := o.tracking(request)

	return held != nil && held.answered.Load()
}

func (o *requests) tracking(request string) *tracked {
	o.lock.Lock()
	defer o.lock.Unlock()

	return o.held[request]
}

func (o *requests) start(ctx context.Context, asked *Request) (context.Context, func()) {
	work, cancel := context.WithCancelCause(ctx)
	stop := func() { cancel(nil) }

	if asked.Within > 0 {
		within := time.Duration(min(asked.Within, mostWithin.Seconds()) * float64(time.Second))
		late, cancelLate := context.WithTimeoutCause(work, within, ErrLate)
		work = late
		stop = func() {
			cancelLate()
			cancel(nil)
		}
	}

	o.lock.Lock()
	if o.held == nil {
		o.held = map[string]*tracked{}
	}
	o.held[asked.Request] = &tracked{cancel: cancel}
	o.lock.Unlock()

	return work, func() {
		o.lock.Lock()
		delete(o.held, asked.Request)
		o.lock.Unlock()

		stop()
	}
}

func (o *requests) drop(request string) {
	if held := o.tracking(request); held != nil {
		held.cancel(ErrDropped)
	}
}

func (a *Link) answer(ctx context.Context, asked *Request) {
	switch asked.Verb {
	case "health":
		a.reply(ctx, asked.Request, a.health())
	case "list":
		query := folders.Query{}
		if err := decode(asked.Args, &query); err != nil {
			a.refuse(ctx, asked.Request, err)

			return
		}

		listed, err := a.Folders.List(ctx, query)
		if err != nil {
			a.refuse(ctx, asked.Request, err)

			return
		}

		a.reply(ctx, asked.Request, listed)
	case "read":
		wanted := Read{}
		if err := decode(asked.Args, &wanted); err != nil {
			a.refuse(ctx, asked.Request, err)

			return
		}

		a.read(ctx, asked.Request, wanted)
	case "hash":
		wanted := Read{}
		if err := decode(asked.Args, &wanted); err != nil {
			a.refuse(ctx, asked.Request, err)

			return
		}

		a.hash(ctx, asked.Request, wanted)
	case verbExtract:
		a.extraction(ctx, asked, false)
	case verbDerive:
		a.extraction(ctx, asked, true)
	case verbWrite:
		a.write(ctx, asked)
	case verbRemove:
		a.remove(ctx, asked)
	case verbFetch:
		a.visit(ctx, asked)
	case verbGit:
		a.git(ctx, asked)
	case verbKeyframes:
		a.keyframes(ctx, asked)
	case verbCut:
		a.cut(ctx, asked)
	case verbBrowse, verbFind, verbPeek, verbPlace, verbExamine, verbModel, verbRelay:
		a.tool(ctx, asked)
	default:
		a.refuse(ctx, asked.Request, fmt.Errorf("xixo link does not know the verb %q", asked.Verb))
	}
}

func (a *Link) hash(ctx context.Context, request string, wanted Read) {
	hashed, err := a.hashed(ctx, wanted)
	if err != nil {
		a.refuse(ctx, request, err)

		return
	}

	a.reply(ctx, request, hashed)
}

func (a *Link) hashed(ctx context.Context, wanted Read) (Hashed, error) {
	opened, err := a.Folders.Open(wanted.Folder, wanted.Path)
	if err != nil {
		return Hashed{}, err
	}
	defer opened.Close()

	defer opened.Forget()

	digest, err := a.digestOf(ctx, opened)
	if err != nil {
		return Hashed{}, err
	}

	return Hashed{Digest: digest, File: opened.Identity}, nil
}

func (a *Link) digestOf(ctx context.Context, opened *folders.Opened) (Digest, error) {
	stamp, known := digests.Of(opened.Info)
	if a.Digests == nil || !known {
		return digested(ctx, opened)
	}

	sum, err := a.Digests.Digest(ctx, stamp, func() (string, int64, digests.Stamp, error) {
		digest, err := digested(ctx, opened)
		if err != nil {
			return "", digest.Size, digests.Stamp{}, err
		}

		after, err := opened.Stat()
		if err != nil {
			return "", digest.Size, digests.Stamp{}, err
		}

		held, _ := digests.Of(after)
		if held != stamp || digest.Size != stamp.Size {
			return "", digest.Size, held, ErrMoving
		}

		return digest.SHA256, digest.Size, held, nil
	})
	if err != nil {
		return Digest{}, err
	}

	return Digest{SHA256: sum, Size: stamp.Size}, nil
}

func (a *Link) read(ctx context.Context, request string, wanted Read) {
	if err := a.lent(); err != nil {
		a.refuse(ctx, request, err)

		return
	}

	opened, err := a.Folders.Open(wanted.Folder, wanted.Path)
	if err != nil {
		a.refuse(ctx, request, err)

		return
	}
	defer opened.Close()

	if wanted.Limit < 0 || wanted.Limit > mostGlimpsed {
		a.refuse(ctx, request, fmt.Errorf("a read is limited to at most %d bytes", mostGlimpsed))

		return
	}

	ranged := wanted.Offset != 0 || wanted.Length != 0
	if ranged && (wanted.Limit != 0 || wanted.Offset < 0 || wanted.Length < 0 || wanted.Offset > opened.Size) {
		a.refuse(ctx, request, errors.New("a read's offset and length name a part of the file, and come without a limit"))

		return
	}

	var source io.Reader = folders.Halting(ctx, opened)
	if wanted.Limit > 0 {
		source = io.LimitReader(source, wanted.Limit)
	}

	if ranged {
		if _, err := opened.Seek(wanted.Offset, io.SeekStart); err != nil {
			a.refuse(ctx, request, err)

			return
		}

		source = folders.Halting(ctx, opened)
		if wanted.Length > 0 {
			source = io.LimitReader(source, wanted.Length)
		}
	}

	buffer := make([]byte, a.Chunk)
	sent := int64(0)

	for seq := 0; ; seq++ {
		count, err := io.ReadFull(source, buffer)

		if count > 0 {
			chunk := Chunk{Request: request, Seq: seq, Data: base64.StdEncoding.EncodeToString(buffer[:count])}
			if a.wire.perform(ctx, "chunk", chunk) != nil {
				return
			}

			sent += int64(count)
		}

		if errors.Is(err, io.EOF) || errors.Is(err, io.ErrUnexpectedEOF) {
			if ranged {
				a.reply(ctx, request, Ranged{Size: sent, Offset: wanted.Offset, Total: opened.Size})
			} else if wanted.Limit > 0 {
				a.reply(ctx, request, Glimpse{Size: sent, Total: opened.Size})
			} else {
				a.reply(ctx, request, Size{Size: sent})
			}

			return
		}

		if err != nil {
			a.refuse(ctx, request, err)

			return
		}
	}
}

func (a *Link) reply(ctx context.Context, request string, result any) {
	if ctx.Err() != nil || !a.requests.answered(request) {
		return
	}

	if err := a.wire.perform(ctx, "reply", Reply{Request: request, OK: true, Result: result}); err != nil {
		a.Log.Warn("a reply did not reach xixo", "request", request, "error", err)
	}
}

func (a *Link) refuse(ctx context.Context, request string, err error) {
	if ctx.Err() != nil || !a.requests.answered(request) {
		return
	}

	if err := a.wire.perform(ctx, "reply", Reply{Request: request, Error: describe(err)}); err != nil {
		a.Log.Warn("a refusal did not reach xixo", "request", request, "error", err)
	}
}

func decode(raw json.RawMessage, into any) error {
	if len(raw) == 0 {
		return errors.New("the request holds no args")
	}

	if err := json.Unmarshal(raw, into); err != nil {
		return fmt.Errorf("the request's args do not fit: %w", err)
	}

	return nil
}

func describe(err error) string {
	switch {
	case errors.Is(err, folders.ErrUnshared), errors.Is(err, folders.ErrOutside), errors.Is(err, folders.ErrOverlaps),
		errors.Is(err, folders.ErrSkipped), errors.Is(err, folders.ErrNotFile), errors.Is(err, folders.ErrChanged),
		errors.Is(err, ErrMoving):
		return err.Error()
	case errors.Is(err, fs.ErrNotExist):
		return "no such file"
	case errors.Is(err, fs.ErrPermission):
		return "xixo link may not read that"
	default:
		return err.Error()
	}
}
