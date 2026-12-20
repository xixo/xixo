package asking

import (
	"context"
	"crypto/rand"
	"encoding/base64"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"runtime"
	"slices"
	"strings"
	"sync"
	"time"
	"unicode"

	"github.com/creack/pty"
)

const (
	mostSessions = 4
	quietAfter   = 90 * time.Second
	keptApart    = 30 * time.Minute
	mostAsked    = 2000
	scratch      = "tmp"
	systemPath   = "/usr/bin:/bin:/usr/sbin:/sbin"
)

var (
	ErrOff         = errors.New("asking is off on this machine. Run xixo-link ask on there to turn it on")
	ErrUnsupported = errors.New("xixo link opens Claude and ChatGPT only on a Mac")
	ErrCrowded     = errors.New("this machine has as many sessions open as it allows")
	ErrGone        = errors.New("that session is no longer on this machine. The note still has what was said")
	ErrDev         = errors.New("dev mode is not on for that folder. Run xixo-link ask dev with the folder on that machine")
	ErrID          = errors.New("that is not a session id")
)

var uuid = regexp.MustCompile(`\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z`)

type Offer struct {
	On    bool     `json:"on"`
	Found []string `json:"found"`
	Dev   []string `json:"dev"`
}

type Asked struct {
	ID    string `json:"id"`
	Do    string `json:"do"`
	Tool  string `json:"tool"`
	Cols  uint16 `json:"cols"`
	Rows  uint16 `json:"rows"`
	Seq   int    `json:"seq"`
	Data  string `json:"data"`
	Taken int64  `json:"taken"`

	Question string `json:"question"`
	Session  string `json:"session"`
	Folder   string `json:"folder"`
}

type Told struct {
	ID    string `json:"id"`
	Event string `json:"event"`
	Seq   int    `json:"seq"`
	Data  string `json:"data,omitempty"`
	Error string `json:"error,omitempty"`

	Tool     string `json:"tool,omitempty"`
	Session  string `json:"session,omitempty"`
	Turn     string `json:"turn,omitempty"`
	Question string `json:"question,omitempty"`
	Said     string `json:"said,omitempty"`
	Folder   string `json:"folder,omitempty"`
}

type Opening struct {
	Tool     string
	Question string
	Session  string
	Folder   string
	Resumes  bool
}

type Keeper struct {
	MCP     string
	Work    string
	Home    string
	Allowed func() bool
	Folders func() []string
	Send    func(context.Context, Told) error
	Log     *slog.Logger
	Start   func(ctx context.Context, wanted Opening, size *pty.Winsize) (*os.File, *exec.Cmd, error)

	lock     sync.Mutex
	sessions map[string]*session
	closed   bool
}

func (k *Keeper) Offer() Offer {
	offer := Offer{On: k.Allowed(), Found: []string{}, Dev: k.folders()}
	if runtime.GOOS != "darwin" {
		return offer
	}

	for _, tool := range Tools {
		if _, err := tool.program(k.Home); err == nil {
			offer.Found = append(offer.Found, tool.Name)
		}
	}

	return offer
}

func (k *Keeper) Take(ctx context.Context, asked Asked) {
	if !uuid.MatchString(asked.ID) {
		k.Log.Warn("xixo asked for a session with a bad id", "error", ErrID)

		return
	}

	if !k.Allowed() {
		k.Close()
		k.refuse(ctx, asked.ID, ErrOff)

		return
	}

	if asked.Do == "open" {
		if err := k.open(ctx, asked); err != nil {
			k.refuse(ctx, asked.ID, err)
		}

		return
	}

	held := k.holding(asked.ID)
	if held == nil {
		if asked.Do != "leave" && asked.Do != "end" {
			k.refuse(ctx, asked.ID, errors.New("that session is no longer open"))
		}

		return
	}

	held.hear()

	switch asked.Do {
	case "type":
		if typed, err := base64.StdEncoding.DecodeString(asked.Data); err == nil {
			held.typed(asked.Seq, typed)
		}
	case "size":
		held.size(sized(asked))
	case "taken":
		held.took(asked.Taken)
	case "leave":
		held.leave(asked.ID)
	case "end":
		held.stop()
	}
}

func (k *Keeper) refuse(ctx context.Context, id string, err error) {
	if sent := k.Send(ctx, Told{ID: id, Event: "refused", Error: err.Error()}); sent != nil {
		k.Log.Warn("a refusal did not reach xixo", "error", sent)
	}
}

func (k *Keeper) holding(id string) *session {
	k.lock.Lock()
	defer k.lock.Unlock()

	for _, held := range k.sessions {
		if held.attachedAs(id) {
			return held
		}
	}

	return nil
}

func (k *Keeper) open(ctx context.Context, asked Asked) error {
	k.lock.Lock()
	defer k.lock.Unlock()

	if k.closed {
		return ErrOff
	}

	if asked.Session != "" && !uuid.MatchString(asked.Session) {
		return ErrID
	}

	if asked.Folder != "" && !slices.Contains(k.folders(), asked.Folder) {
		return ErrDev
	}

	wanted := Opening{
		Tool: asked.Tool, Question: plain(asked.Question), Session: asked.Session, Folder: asked.Folder, Resumes: asked.Session != "",
	}
	key := asked.Tool + "\n" + asked.Folder

	if past := k.keeps(wanted, time.Time{}); wanted.Resumes && (past == nil || !past.holds(asked.Session)) {
		return ErrGone
	}

	if held := k.sessions[key]; held != nil && wanted.Resumes && !held.within(asked.Session) {
		delete(k.sessions, key)
		held.stop()
	}

	if held := k.sessions[key]; held != nil {
		if !held.attachedAs(asked.ID) {
			held.attach(asked.ID, sized(asked))
			held.suggest(wanted.Question)
		}

		return nil
	}

	if len(k.sessions) >= mostSessions {
		return ErrCrowded
	}

	if _, err := named(asked.Tool); err != nil {
		return err
	}

	start := k.Start
	if start == nil {
		start = k.start
	}

	began := time.Now().Add(-time.Second)
	if wanted.Folder != "" && !wanted.Resumes {
		wanted.Session = fresh()
	}

	terminal, command, err := start(ctx, wanted, sized(asked))
	if err != nil {
		return err
	}

	held := opened(k, terminal, command)
	held.tool, held.folder, held.kept = wanted.Tool, wanted.Folder, k.keeps(wanted, began)

	if k.sessions == nil {
		k.sessions = map[string]*session{}
	}

	k.sessions[key] = held
	held.attach(asked.ID, nil)
	held.run(ctx, func() { k.forget(key, held) })

	return nil
}

func (k *Keeper) forget(tool string, held *session) {
	k.lock.Lock()
	defer k.lock.Unlock()

	if k.sessions[tool] == held {
		delete(k.sessions, tool)
	}
}

func (k *Keeper) Close() {
	k.lock.Lock()
	open := []*session{}
	for _, held := range k.sessions {
		open = append(open, held)
	}
	k.lock.Unlock()

	for _, held := range open {
		held.stop()
	}
}

func (k *Keeper) Finish() {
	k.lock.Lock()
	k.closed = true
	k.lock.Unlock()

	k.Close()
}

func (k *Keeper) start(_ context.Context, wanted Opening, size *pty.Winsize) (*os.File, *exec.Cmd, error) {
	if runtime.GOOS != "darwin" {
		return nil, nil, ErrUnsupported
	}

	tool, err := named(wanted.Tool)
	if err != nil {
		return nil, nil, err
	}

	home, err := filepath.EvalSymlinks(k.Home)
	if err != nil {
		return nil, nil, err
	}

	program, err := tool.program(home)
	if err != nil {
		return nil, nil, err
	}

	if _, err := os.Stat(sandboxExec); err != nil {
		return nil, nil, err
	}

	var command *exec.Cmd
	if wanted.Folder != "" {
		command, err = k.dev(tool, program, home, wanted)
	} else {
		command, err = k.confined(tool, program, home, wanted)
	}

	if err != nil {
		return nil, nil, err
	}

	terminal, err := pty.StartWithSize(command, size)

	return terminal, command, err
}

func (k *Keeper) confined(tool Tool, program, home string, wanted Opening) (*exec.Cmd, error) {
	if err := os.MkdirAll(filepath.Join(k.Work, scratch), 0o700); err != nil {
		return nil, err
	}

	work, err := filepath.EvalSymlinks(k.Work)
	if err != nil {
		return nil, err
	}

	arguments := append([]string{"-p", tool.profile(program, home, work), program}, tool.Arguments(k.MCP)...)
	command := exec.Command(sandboxExec, append(arguments, wanted.rest()...)...)
	command.Dir = work
	command.Env = append(environment(home, filepath.Join(work, scratch)), tool.Variables...)

	return command, nil
}

func (o Opening) rest() []string {
	held := []string{}

	if o.Resumes {
		held = append(held, "--resume", o.Session)
	} else if o.Session != "" && o.Tool == Claude {
		held = append(held, "--session-id", o.Session)
	}

	if o.Question != "" {
		held = append(held, "--", o.Question)
	}

	return held
}

func (k *Keeper) folders() []string {
	if k.Folders == nil || !k.Allowed() {
		return []string{}
	}

	return k.Folders()
}

func (k *Keeper) still(folder string) bool {
	return k.Allowed() && (folder == "" || slices.Contains(k.folders(), folder))
}

func fresh() string {
	held := make([]byte, 16)
	_, _ = rand.Read(held)
	held[6], held[8] = held[6]&0x0f|0x40, held[8]&0x3f|0x80

	return fmt.Sprintf("%x-%x-%x-%x-%x", held[:4], held[4:6], held[6:8], held[8:10], held[10:])
}

func environment(home, temporary string) []string {
	held := []string{
		"HOME=" + home, "PATH=" + systemPath, "SHELL=/bin/zsh",
		"TERM=xterm-256color", "COLORTERM=truecolor", "LANG=en_US.UTF-8",
		"TMPDIR=" + temporary, "CLAUDE_CODE_TMPDIR=" + temporary,
	}

	for _, name := range []string{"USER", "LOGNAME"} {
		if value := os.Getenv(name); value != "" {
			held = append(held, name+"="+value)
		}
	}

	return held
}

func sized(asked Asked) *pty.Winsize {
	within := func(value, least, most, usual uint16) uint16 {
		if value == 0 {
			return usual
		}

		return min(max(value, least), most)
	}

	return &pty.Winsize{Cols: within(asked.Cols, 20, 500, 100), Rows: within(asked.Rows, 5, 300, 30)}
}

func plain(question string) string {
	words := strings.FieldsFunc(question, func(held rune) bool {
		return unicode.IsSpace(held) || !unicode.IsPrint(held)
	})

	held := []rune(strings.Join(words, " "))

	return string(held[:min(len(held), mostAsked)])
}

func (k *Keeper) keeps(wanted Opening, since time.Time) *kept {
	tool, err := named(wanted.Tool)
	if err != nil || tool.Transcripts == nil {
		return nil
	}

	home, err := filepath.EvalSymlinks(k.Home)
	if err != nil {
		return nil
	}

	dir, only := k.Work, ""
	if wanted.Folder != "" {
		dir, only = wanted.Folder, wanted.Session

		if home, err = k.devHome(); err != nil {
			return nil
		}
	}

	work, err := filepath.EvalSymlinks(dir)
	if err != nil {
		return nil
	}

	return &kept{dir: tool.Transcripts(home, work), since: since, files: map[string]*reading{}, only: only, now: only}
}
