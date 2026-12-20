package asking

import (
	"bytes"
	"context"
	"encoding/base64"
	"os"
	"os/exec"
	"sync"
	"syscall"
	"time"

	"github.com/creack/pty"
)

const (
	piece      = 32 << 10
	gathered   = 25 * time.Millisecond
	mostAhead  = 512 << 10
	mostQueued = 1 << 20
	replayed   = 256 << 10
	mostEarly  = 256
	mostTyped  = 1024
	keptEvery  = 2 * time.Second
	lostAfter  = 3 * time.Second
	hungAfter  = 3 * time.Second
)

type session struct {
	keeper   *Keeper
	terminal *os.File
	command  *exec.Cmd

	lock    sync.Mutex
	changed *sync.Cond
	id      string
	seq     int
	sent    int64
	taken   int64
	queue   []byte
	recent  []byte
	ended   bool
	halted  bool
	heard   time.Time
	apart   time.Time

	typing  sync.Mutex
	next    int
	early   map[int][]byte
	waiting time.Time
	keys    chan []byte

	stopping sync.Once

	tool    string
	folder  string
	kept    *kept
	keeping sync.Mutex
	untold  []Turn
}

func opened(keeper *Keeper, terminal *os.File, command *exec.Cmd) *session {
	held := &session{keeper: keeper, terminal: terminal, command: command, early: map[int][]byte{}, heard: time.Now(), keys: make(chan []byte, mostTyped)}
	held.changed = sync.NewCond(&held.lock)

	return held
}

func (s *session) attachedAs(id string) bool {
	s.lock.Lock()
	defer s.lock.Unlock()

	return id != "" && s.id == id
}

func (s *session) attach(id string, size *pty.Winsize) {
	s.typing.Lock()
	s.next, s.early, s.waiting = 0, map[int][]byte{}, time.Time{}
	s.typing.Unlock()

	s.lock.Lock()
	before := s.id
	s.id, s.seq, s.sent, s.taken = id, 0, 0, 0
	s.queue = append([]byte{}, whole(s.recent)...)
	s.heard, s.apart = time.Now(), time.Time{}
	s.changed.Broadcast()
	s.lock.Unlock()

	if before != "" {
		go s.tell(Told{ID: before, Event: "moved"})
	}

	if size != nil {
		s.size(&pty.Winsize{Cols: size.Cols, Rows: size.Rows - 1})
		s.size(size)
	}
}

func whole(recent []byte) []byte {
	if len(recent) < replayed {
		return recent
	}

	if at := bytes.IndexByte(recent, '\x1b'); at > 0 {
		return recent[at:]
	}

	return recent
}

func (s *session) leave(id string) {
	s.lock.Lock()
	defer s.lock.Unlock()

	if s.id != id {
		return
	}

	s.id, s.queue, s.apart = "", nil, time.Now()
	s.changed.Broadcast()
}

func (s *session) hear() {
	s.lock.Lock()
	defer s.lock.Unlock()

	s.heard = time.Now()
}

func (s *session) took(taken int64) {
	s.lock.Lock()
	defer s.lock.Unlock()

	if taken > s.taken && taken <= s.sent {
		s.taken = taken
		s.changed.Broadcast()
	}
}

func (s *session) size(size *pty.Winsize) {
	if err := pty.Setsize(s.terminal, size); err != nil {
		s.keeper.Log.Debug("a session's size did not change", "error", err)
	}
}

func (s *session) typed(seq int, data []byte) {
	s.typing.Lock()
	defer s.typing.Unlock()

	if seq < s.next || len(s.early) >= mostEarly {
		return
	}

	s.early[seq] = data
	s.write()

	if len(s.early) == 0 {
		s.waiting = time.Time{}
	} else if s.waiting.IsZero() {
		s.waiting = time.Now()
	}
}

func (s *session) write() {
	for {
		data, ready := s.early[s.next]
		if !ready {
			return
		}

		delete(s.early, s.next)
		s.next++

		select {
		case s.keys <- data:
		default:
			s.keeper.Log.Warn("a session takes no more typing until its program reads what it has")

			return
		}
	}
}

func (s *session) suggest(question string) {
	if question == "" {
		return
	}

	select {
	case s.keys <- []byte("\x1b[200~" + question + "\x1b[201~"):
	default:
	}
}

func (s *session) enter(done <-chan struct{}) {
	for {
		select {
		case <-done:
			return
		case data := <-s.keys:
			if _, err := s.terminal.Write(data); err != nil {
				return
			}
		}
	}
}

func (s *session) skip() {
	s.typing.Lock()
	defer s.typing.Unlock()

	if len(s.early) == 0 || s.waiting.IsZero() || time.Since(s.waiting) < lostAfter {
		return
	}

	first := -1
	for seq := range s.early {
		if first < 0 || seq < first {
			first = seq
		}
	}

	s.next, s.waiting = first, time.Time{}
	s.write()
}

func (s *session) run(ctx context.Context, forget func()) {
	done := make(chan struct{})

	go s.watch(ctx, done)
	go s.send()
	go s.enter(done)
	go s.keep(done)
	go func() {
		s.read()

		err := s.command.Wait()

		s.lock.Lock()
		s.ended = true
		s.changed.Broadcast()
		s.lock.Unlock()

		s.terminal.Close()
		close(done)
		forget()

		s.keeper.Log.Info("a session ended", "program", s.command.Path, "error", err)
	}()
}

func (s *session) read() {
	buffer := make([]byte, piece)

	for {
		count, err := s.terminal.Read(buffer)

		if count > 0 {
			s.lock.Lock()
			s.recent = append(s.recent, buffer[:count]...)
			if over := len(s.recent) - replayed; over > 0 {
				s.recent = append([]byte{}, s.recent[over:]...)
			}

			if s.id != "" {
				s.queue = append(s.queue, buffer[:count]...)
				s.changed.Broadcast()
			}

			for s.id != "" && len(s.queue) >= mostQueued && !s.halted {
				s.changed.Wait()
			}
			s.lock.Unlock()
		}

		if err != nil {
			return
		}
	}
}

func (s *session) send() {
	for {
		s.lock.Lock()
		for !s.ended && (s.id == "" || len(s.queue) == 0 || s.sent-s.taken >= mostAhead) {
			s.changed.Wait()
		}

		if s.ended && (s.id == "" || len(s.queue) == 0 || s.sent-s.taken >= mostAhead) {
			told := Told{ID: s.id, Event: "ended", Seq: s.seq}
			s.lock.Unlock()

			if told.ID != "" {
				s.tell(told)
			}

			return
		}
		s.lock.Unlock()

		time.Sleep(gathered)

		s.lock.Lock()
		if s.id == "" || len(s.queue) == 0 {
			s.lock.Unlock()

			continue
		}

		count := min(len(s.queue), piece)
		told := Told{ID: s.id, Event: "data", Seq: s.seq, Data: base64.StdEncoding.EncodeToString(s.queue[:count])}
		s.queue = append([]byte{}, s.queue[count:]...)
		s.seq++
		s.sent += int64(count)
		s.changed.Broadcast()
		s.lock.Unlock()

		s.tell(told)
	}
}

func (s *session) tell(told Told) {
	ctx, cancel := context.WithTimeout(context.Background(), quietAfter)
	defer cancel()

	if err := s.keeper.Send(ctx, told); err != nil {
		s.keeper.Log.Warn("a session's output did not reach xixo", "error", err)
		s.leave(told.ID)
	}
}

func (s *session) watch(ctx context.Context, done <-chan struct{}) {
	ticker := time.NewTicker(time.Second)
	defer ticker.Stop()

	for {
		select {
		case <-done:
			return
		case <-ctx.Done():
			s.stop()

			return
		case <-ticker.C:
		}

		if !s.keeper.still(s.folder) {
			s.stop()

			return
		}

		s.skip()

		s.lock.Lock()
		id, quiet := s.id, time.Since(s.heard) > quietAfter
		expired := !s.apart.IsZero() && time.Since(s.apart) > keptApart
		s.lock.Unlock()

		if id != "" && quiet {
			s.leave(id)
		}

		if expired {
			s.stop()

			return
		}
	}
}

func (s *session) stop() {
	s.stopping.Do(func() {
		process := s.command.Process
		if process == nil {
			return
		}

		s.lock.Lock()
		s.halted = true
		s.changed.Broadcast()
		s.lock.Unlock()

		_ = syscall.Kill(-process.Pid, syscall.SIGHUP)

		go func() {
			time.Sleep(hungAfter)

			s.lock.Lock()
			ended := s.ended
			s.lock.Unlock()

			if !ended {
				_ = syscall.Kill(-process.Pid, syscall.SIGKILL)
			}
		}()
	})
}

func (s *session) keep(done <-chan struct{}) {
	if s.kept == nil {
		return
	}

	ticker := time.NewTicker(keptEvery)
	defer ticker.Stop()

	for {
		select {
		case <-done:
			s.tellKept()

			return
		case <-ticker.C:
			s.tellKept()
		}
	}
}

func (s *session) tellKept() {
	s.keeping.Lock()
	defer s.keeping.Unlock()

	s.untold = append(s.untold, s.kept.fresh()...)

	for len(s.untold) > 0 {
		turn := s.untold[0]

		s.lock.Lock()
		id := s.id
		s.lock.Unlock()

		ctx, cancel := context.WithTimeout(context.Background(), quietAfter)
		err := s.keeper.Send(ctx, Told{
			ID: id, Event: "turn", Tool: s.tool, Session: turn.Session, Turn: turn.ID, Question: turn.Question, Said: turn.Said, Folder: s.folder,
		})
		cancel()

		if err != nil {
			s.keeper.Log.Warn("a turn did not reach xixo, and is sent again", "error", err)

			return
		}

		s.untold = s.untold[1:]
	}
}

func (s *session) within(session string) bool {
	if s.kept == nil {
		return false
	}

	s.keeping.Lock()
	defer s.keeping.Unlock()

	return s.kept.now == session
}
