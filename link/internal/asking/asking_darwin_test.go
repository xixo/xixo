package asking

import (
	"bytes"
	"context"
	"encoding/base64"
	"fmt"
	"log/slog"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

const (
	first  = "11111111-1111-4111-8111-111111111111"
	second = "22222222-2222-4222-8222-222222222222"
)

type heard struct {
	lock   sync.Mutex
	output map[string]*bytes.Buffer
	next   map[string]int
	events map[string][]Told
	broken bool
}

func (h *heard) take(_ context.Context, told Told) error {
	h.lock.Lock()
	defer h.lock.Unlock()

	if told.Event != "data" {
		h.events[told.ID] = append(h.events[told.ID], told)

		return nil
	}

	data, _ := base64.StdEncoding.DecodeString(told.Data)
	if h.output[told.ID] == nil {
		h.output[told.ID] = &bytes.Buffer{}
	}

	h.broken = h.broken || told.Seq != h.next[told.ID] || len(data) > piece
	h.next[told.ID]++
	h.output[told.ID].Write(data)

	return nil
}

func (h *heard) said(id string) string {
	h.lock.Lock()
	defer h.lock.Unlock()

	if h.output[id] == nil {
		return ""
	}

	return h.output[id].String()
}

func (h *heard) told(id, event string) *Told {
	h.lock.Lock()
	defer h.lock.Unlock()

	for _, told := range h.events[id] {
		if told.Event == event {
			return &told
		}
	}

	return nil
}

func eventually(t *testing.T, what string, done func() bool) {
	t.Helper()

	for end := time.Now().Add(15 * time.Second); time.Now().Before(end); time.Sleep(10 * time.Millisecond) {
		if done() {
			return
		}
	}

	t.Fatal("it never came to pass: " + what)
}

func keeping(t *testing.T) (*Keeper, *heard, *atomic.Bool, string) {
	t.Helper()

	under, err := os.UserHomeDir()
	if err != nil {
		t.Fatal(err)
	}

	home, err := os.MkdirTemp(under, ".xixo-asking-test-")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { os.RemoveAll(home) })

	program := filepath.Join(home, ".local/share/claude/versions/1")
	if built, err := exec.Command("go", "build", "-o", program, "./testdata/probe").CombinedOutput(); err != nil {
		t.Fatalf("%v: %s", err, built)
	}

	for _, dir := range []string{".local/bin", ".claude/plugins", "Documents"} {
		if err := os.MkdirAll(filepath.Join(home, dir), 0o700); err != nil {
			t.Fatal(err)
		}
	}

	if err := os.Symlink(program, filepath.Join(home, ".local/bin/claude")); err != nil {
		t.Fatal(err)
	}

	if err := os.WriteFile(filepath.Join(home, "Documents/private.txt"), []byte("private"), 0o600); err != nil {
		t.Fatal(err)
	}

	t.Setenv("PATH", "/usr/bin:/bin")

	allowed := &atomic.Bool{}
	allowed.Store(true)

	got := &heard{output: map[string]*bytes.Buffer{}, next: map[string]int{}, events: map[string][]Told{}}
	held := &Keeper{
		MCP: "https://xixo.example.com/mcp", Work: filepath.Join(home, "state/ask"), Home: home,
		Allowed: allowed.Load, Send: got.take, Log: slog.New(slog.DiscardHandler),
	}
	t.Cleanup(held.Finish)

	return held, got, allowed, home
}

func typing(held *Keeper, id string, seq int, text string) {
	held.Take(context.Background(), Asked{ID: id, Do: "type", Seq: seq, Data: base64.StdEncoding.EncodeToString([]byte(text))})
}

func TestOnlyTheProgramItselfRuns(t *testing.T) {
	held, got, _, home := keeping(t)

	if offer := held.Offer(); !offer.On || fmt.Sprint(offer.Found) != "[claude]" {
		t.Fatalf("offer %+v", offer)
	}

	held.Take(t.Context(), Asked{ID: first, Do: "open", Tool: Claude})
	eventually(t, "the program starts", func() bool { return strings.Contains(got.said(first), "ready --restricted") })

	listener, err := net.Listen("unix", filepath.Join(os.TempDir(), fmt.Sprintf("ask-%d.sock", os.Getpid())))
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()

	shared := fmt.Sprintf("/private/tmp/xixo-asking-test-%d", os.Getpid())
	if err := os.WriteFile(shared, []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	defer os.Remove(shared)

	denied := []string{
		"dial " + listener.Addr().String(), "read " + shared, "write " + shared,
		"run /bin/sh", "run /bin/zsh", "run /usr/bin/env", "run /usr/bin/osascript", "run /usr/bin/git",
		"read " + home + "/Documents/private.txt",
		"write " + home + "/Documents/new.txt", "write " + home + "/.zshrc", "write " + home + "/.claude/settings.json",
		"write " + home + "/.claude/plugins/x", "write " + home + "/.claude/CLAUDE.md", "write " + home + "/.local/share/claude/versions/1",
	}
	allowed := []string{"write " + home + "/.claude/kept", "read " + home + "/.claude/kept", "write " + home + "/.claude.json", "write " + home + "/state/ask/x", "write " + home + "/state/ask/tmp/x", "find localhost"}

	for seq, line := range append(append([]string{}, denied...), allowed...) {
		typing(held, first, seq, line+"\n")
		eventually(t, line, func() bool { return strings.Contains(got.said(first), "did "+line+": ") })
	}

	for _, line := range denied {
		if strings.Contains(got.said(first), "did "+line+": <nil>.") {
			t.Errorf("the sandbox allowed %s", line)
		}
	}

	for _, line := range allowed {
		if !strings.Contains(got.said(first), "did "+line+": <nil>.") {
			t.Errorf("the sandbox stopped %s", line)
		}
	}
}

func TestTheProgramInheritsNoSecrets(t *testing.T) {
	held, got, _, _ := keeping(t)
	t.Setenv("ANTHROPIC_API_KEY", "a-secret")

	held.Take(t.Context(), Asked{ID: first, Do: "open", Tool: Claude})
	typing(held, first, 0, "env\n")
	eventually(t, "the environment", func() bool { return strings.Contains(got.said(first), "did env") })

	if strings.Contains(got.said(first), "a-secret") || !strings.Contains(got.said(first), "TERM=xterm-256color") {
		t.Errorf("environment %s", got.said(first))
	}
}

func TestAQuestionIsOneArgumentAndAnOpenSessionOnlyGetsItTyped(t *testing.T) {
	held, got, _, _ := keeping(t)

	held.Take(t.Context(), Asked{ID: first, Do: "open", Tool: Claude, Question: "--settings\x1b[31m what\r\n broke; $(id)"})
	eventually(t, "the question", func() bool {
		return strings.Contains(strings.ReplaceAll(got.said(first), "\r\n", ""), "-- --settings [31m what broke; $(id)")
	})

	held.Take(t.Context(), Asked{ID: second, Do: "open", Tool: Claude, Question: "and\r\nnow"})
	eventually(t, "the typed question", func() bool { return strings.Contains(got.said(second), "and now") })

	if strings.Contains(got.said(second), "did") {
		t.Error("the question was sent without the person sending it")
	}
}

func TestFinishedTurnsAreToldAndASessionResumesOnlyFromTheAskFolder(t *testing.T) {
	held, got, _, home := keeping(t)

	home, err := filepath.EvalSymlinks(home)
	if err != nil {
		t.Fatal(err)
	}

	dir := claudeTranscripts(home, filepath.Join(home, "state/ask"))
	if err := os.MkdirAll(dir, 0o700); err != nil {
		t.Fatal(err)
	}

	older := "33333333-3333-4333-8333-333333333333"
	if err := os.WriteFile(filepath.Join(dir, older+".jsonl"), []byte(said("u0", "Before?", "Earlier.")), 0o600); err != nil {
		t.Fatal(err)
	}
	long := time.Now().Add(-time.Hour)
	if err := os.Chtimes(filepath.Join(dir, older+".jsonl"), long, long); err != nil {
		t.Fatal(err)
	}

	held.Take(t.Context(), Asked{ID: first, Do: "open", Tool: Claude})
	eventually(t, "the program starts", func() bool { return strings.Contains(got.said(first), "ready") })

	if err := os.WriteFile(filepath.Join(dir, second+".jsonl"), []byte(said("u1", "What broke?", "The pump.")), 0o600); err != nil {
		t.Fatal(err)
	}
	eventually(t, "the turn is told", func() bool { return got.told(first, "turn") != nil })

	if told := got.told(first, "turn"); told.Session != second || told.Tool != Claude || told.Turn != "u1" || told.Question != "What broke?" || told.Said != "The pump." {
		t.Errorf("told %+v", told)
	}

	held.Take(t.Context(), Asked{ID: second, Do: "open", Tool: Claude, Session: first})
	if told := got.told(second, "refused"); told == nil || told.Error != ErrGone.Error() {
		t.Errorf("told %+v", told)
	}

	third := "44444444-4444-4444-8444-444444444444"
	held.Take(t.Context(), Asked{ID: third, Do: "open", Tool: Claude, Session: older})
	eventually(t, "the session resumes", func() bool {
		return strings.Contains(strings.ReplaceAll(got.said(third), "\r\n", ""), "--resume "+older)
	})
}

func said(id, question, answer string) string {
	return fmt.Sprintf(`{"type":"user","uuid":"%s","message":{"role":"user","content":"%s"}}
{"type":"assistant","message":{"id":"m%s","stop_reason":"end_turn","content":[{"type":"text","text":"%s"}]}}
`, id, question, id, answer)
}

func TestNothingElseCanBeNamed(t *testing.T) {
	held, got, _, _ := keeping(t)

	for _, name := range []string{"bash", "/bin/sh", "../../bin/sh", "", "claude; sh", "codex"} {
		delete(got.events, first)
		held.Take(t.Context(), Asked{ID: first, Do: "open", Tool: name})

		if got.told(first, "refused") == nil {
			t.Errorf("%q was opened", name)
		}
	}
}

func TestAMachineThatIsOffOpensNothingAndTurningItOffEndsWhatIsOpen(t *testing.T) {
	held, got, allowed, _ := keeping(t)

	held.Take(t.Context(), Asked{ID: first, Do: "open", Tool: Claude})
	eventually(t, "the program starts", func() bool { return strings.Contains(got.said(first), "ready") })

	allowed.Store(false)
	eventually(t, "the session ends", func() bool { return got.told(first, "ended") != nil })

	held.Take(t.Context(), Asked{ID: second, Do: "open", Tool: Claude})
	if told := got.told(second, "refused"); told == nil || told.Error != ErrOff.Error() {
		t.Errorf("told %+v", told)
	}
}

func TestTypingArrivesInOrderAndOnce(t *testing.T) {
	held, got, _, _ := keeping(t)

	held.Take(t.Context(), Asked{ID: first, Do: "open", Tool: Claude})
	typing(held, first, 2, "c\n")
	typing(held, first, 1, "b")
	typing(held, first, 0, "a")
	typing(held, first, 1, "b")
	eventually(t, "the line", func() bool { return strings.Contains(got.said(first), "did abc :") })
}

func TestASecondScreenTakesTheSessionOverWithWhatWasSaid(t *testing.T) {
	held, got, _, _ := keeping(t)

	held.Take(t.Context(), Asked{ID: first, Do: "open", Tool: Claude})
	typing(held, first, 0, "hello\n")
	eventually(t, "the answer", func() bool { return strings.Contains(got.said(first), "did hello") })

	held.Take(t.Context(), Asked{ID: second, Do: "open", Tool: Claude})
	eventually(t, "the replay", func() bool { return strings.Contains(got.said(second), "did hello") })
	eventually(t, "the first is told", func() bool { return got.told(first, "moved") != nil })

	typing(held, first, 1, "stolen\n")
	typing(held, second, 0, "mine\n")
	eventually(t, "the second types", func() bool { return strings.Contains(got.said(second), "did mine") })

	if strings.Contains(got.said(second), "stolen") {
		t.Error("the first screen still types")
	}

	held.Take(t.Context(), Asked{ID: second, Do: "end"})
	eventually(t, "the session ends", func() bool { return got.told(second, "ended") != nil })
}

func TestOutputWaitsUntilItIsTaken(t *testing.T) {
	held, got, _, _ := keeping(t)

	held.Take(t.Context(), Asked{ID: first, Do: "open", Tool: Claude})
	typing(held, first, 0, "flood\n")
	eventually(t, "output up to the limit", func() bool { return len(got.said(first)) >= mostAhead })
	time.Sleep(300 * time.Millisecond)

	if ahead := len(got.said(first)); ahead > mostAhead+piece {
		t.Fatalf("%d bytes were sent before any were taken", ahead)
	}

	eventually(t, "the rest", func() bool {
		held.Take(context.Background(), Asked{ID: first, Do: "taken", Taken: int64(len(got.said(first)))})

		return strings.Contains(got.said(first), "did flood")
	})

	if got.broken {
		t.Error("output arrived out of order or in pieces that are too large")
	}
}

func TestAFloodNobodyTakesStillStops(t *testing.T) {
	held, got, _, _ := keeping(t)

	held.Take(t.Context(), Asked{ID: first, Do: "open", Tool: Claude})
	typing(held, first, 0, "flood\n")
	eventually(t, "output up to the limit", func() bool { return len(got.said(first)) >= mostAhead })

	held.Finish()
	eventually(t, "the session ends", func() bool { return got.told(first, "ended") != nil })
}

func TestDevModeRunsCommandsOnlyInAFolderTheMachineNamed(t *testing.T) {
	held, got, allowed, home := keeping(t)
	folder := filepath.Join(home, "Documents")

	held.Take(t.Context(), Asked{ID: first, Do: "open", Tool: Claude, Folder: folder})
	if told := got.told(first, "refused"); told == nil || told.Error != ErrDev.Error() {
		t.Fatalf("told %+v", told)
	}

	named := &atomic.Bool{}
	named.Store(true)
	held.Folders = func() []string {
		if named.Load() {
			return []string{folder}
		}

		return []string{}
	}

	held.Take(t.Context(), Asked{ID: second, Do: "open", Tool: Claude, Folder: filepath.Join(folder, "..")})
	if got.told(second, "refused") == nil {
		t.Error("a folder the machine did not name was opened")
	}

	third := "33333333-3333-4333-8333-333333333333"
	held.Take(t.Context(), Asked{ID: third, Do: "open", Tool: Claude, Folder: folder})
	eventually(t, "the program starts", func() bool { return strings.Contains(got.said(third), "--session-id ") })

	for seq, line := range []string{"run /usr/bin/true", "write " + folder + "/new.txt"} {
		typing(held, third, seq, line+"\n")
		eventually(t, line, func() bool { return strings.Contains(got.said(third), "did "+line+": <nil>.") })
	}

	if strings.Contains(got.said(third), "--restricted") {
		t.Error("dev mode was restricted")
	}

	named.Store(false)
	eventually(t, "the session ends when the folder is taken away", func() bool { return got.told(third, "ended") != nil })

	named.Store(true)
	allowed.Store(false)
	if offer := held.Offer(); offer.On || len(offer.Dev) != 0 {
		t.Errorf("offer %+v", offer)
	}
}

func TestDevModeTellsOnlyItsOwnSession(t *testing.T) {
	dir := t.TempDir()
	for _, session := range []string{first, second} {
		if err := os.WriteFile(filepath.Join(dir, session+".jsonl"), []byte(said("u"+session, "What?", "That.")), 0o600); err != nil {
			t.Fatal(err)
		}
	}

	held := &kept{dir: dir, since: time.Now().Add(-time.Minute), files: map[string]*reading{}, only: second}
	if turns := held.fresh(); len(turns) != 1 || turns[0].Session != second {
		t.Errorf("turns %+v", turns)
	}
}

func TestDevModeIsKeptToItsFolder(t *testing.T) {
	held, got, _, home := keeping(t)
	folder, beside := filepath.Join(home, "Projects/xixo"), filepath.Join(home, "Projects/xixo-other")
	held.Folders = func() []string { return []string{folder} }

	for _, dir := range []string{folder, beside, filepath.Join(folder, ".claude")} {
		if err := os.MkdirAll(dir, 0o700); err != nil {
			t.Fatal(err)
		}
	}

	if said, err := exec.Command("git", "init", "-q", folder).CombinedOutput(); err != nil {
		t.Fatalf("%v: %s", err, said)
	}

	for _, path := range []string{filepath.Join(beside, "private.txt"), filepath.Join(folder, "open.txt")} {
		if err := os.WriteFile(path, []byte("x"), 0o600); err != nil {
			t.Fatal(err)
		}
	}

	held.Take(t.Context(), Asked{ID: first, Do: "open", Tool: Claude, Folder: folder})
	eventually(t, "the program starts", func() bool { return strings.Contains(got.said(first), "ready") })

	seq := 0
	says := func(line string, works bool) {
		t.Helper()
		typing(held, first, seq, line+"\n")
		seq++
		eventually(t, line, func() bool { return strings.Contains(got.said(first), "did "+line+": ") })

		if strings.Contains(got.said(first), "did "+line+": <nil>.") != works {
			t.Errorf("%s: works should be %v", line, works)
		}
	}

	for _, line := range []string{
		"run /usr/bin/true", "read " + folder + "/open.txt", "write " + folder + "/new.txt", "write " + folder + "/.git/index.lock",
	} {
		says(line, true)
	}

	for _, line := range []string{
		"read " + beside + "/private.txt", "write " + beside + "/new.txt", "read " + home + "/Documents/private.txt",
		"write " + home + "/.zshrc", "write " + home + "/.claude/settings.json", "write " + home + "/.claude.json",
		"write " + folder + "/.git/config", "write " + folder + "/.git/CONFIG", "write " + folder + "/.git/hooks/pre-commit",
		"write " + folder + "/.git/commondir", "write " + folder + "/.claude/settings.json", "write " + folder + "/.mcp.json",
		"write /private/tmp/xixo-asking-new", "run /usr/bin/open", "run /usr/bin/security", "run /bin/launchctl",
		"run /usr/bin/osascript",
	} {
		says(line, false)

		if !strings.Contains(got.said(first), "did "+line+": ") || !strings.Contains(strings.Split(got.said(first), "did "+line+": ")[1], "operation not permitted") {
			t.Errorf("%s: the sandbox did not refuse it", line)
		}
	}

	typing(held, first, seq, "env\n")
	eventually(t, "a home of its own", func() bool { return strings.Contains(got.said(first), "HOME="+home+"/state/ask-dev/home") })
}

func TestDevModeRefusesAFolderThatHoldsTooMuch(t *testing.T) {
	home, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}

	for folder, fine := range map[string]bool{
		"/": false, filepath.Dir(home): false, home: false, home + "/Library/Caches": false, home + "/.claude": false,
		home + "/Projects/xixo": true, "/opt/code": true,
	} {
		if err := DevFolder(home, folder); (err == nil) != fine {
			t.Errorf("%s: %v", folder, err)
		}
	}
}

func TestAWorktreeSharesOnlyItsOwnRepository(t *testing.T) {
	dir, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}

	folder, shared := filepath.Join(dir, "tree"), filepath.Join(dir, "main/.git")
	for _, path := range []string{folder, filepath.Join(shared, "worktrees/tree"), filepath.Join(dir, "elsewhere/worktrees/tree")} {
		if err := os.MkdirAll(path, 0o700); err != nil {
			t.Fatal(err)
		}
	}

	for said, want := range map[string]string{
		filepath.Join(shared, "worktrees/tree"):        shared,
		filepath.Join(dir, "elsewhere/worktrees/tree"): filepath.Join(folder, ".git"),
		"../main/.git/worktrees/tree":                  filepath.Join(folder, ".git"),
	} {
		if err := os.WriteFile(filepath.Join(folder, ".git"), []byte("gitdir: "+said+"\n"), 0o600); err != nil {
			t.Fatal(err)
		}

		if got := repository(folder); got != want {
			t.Errorf("%s: %s", said, got)
		}
	}
}
