package asking

import (
	"bytes"
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"time"
)

const (
	slugged     = 200
	mostRead    = 64 << 20
	mostSaid    = 40 << 10
	transcripts = ".jsonl"
)

var unslugged = regexp.MustCompile(`[^a-zA-Z0-9]`)

var unasked = []string{"<command-", "<local-command", "<bash-", "<task-", "<system-reminder"}

type Turn struct {
	Session  string
	ID       string
	Question string
	Said     string
}

type kept struct {
	dir   string
	since time.Time
	files map[string]*reading
	now   string
	only  string
}

type reading struct {
	offset  int64
	turn    Turn
	message string
}

type line struct {
	Type    string `json:"type"`
	UUID    string `json:"uuid"`
	Meta    bool   `json:"isMeta"`
	Side    bool   `json:"isSidechain"`
	Failed  bool   `json:"isApiErrorMessage"`
	Message struct {
		ID      string          `json:"id"`
		Stop    string          `json:"stop_reason"`
		Content json.RawMessage `json:"content"`
	} `json:"message"`
}

func claudeTranscripts(home, work string) string {
	slug := unslugged.ReplaceAllString(work, "-")
	under := filepath.Join(home, ".claude/projects")

	if len(slug) > slugged {
		if found, _ := filepath.Glob(filepath.Join(under, slug[:slugged]+"*")); len(found) > 0 {
			return found[0]
		}
	}

	return filepath.Join(under, slug)
}

func (k *kept) holds(session string) bool {
	info, err := os.Stat(filepath.Join(k.dir, session+transcripts))

	return err == nil && info.Mode().IsRegular()
}

func (k *kept) fresh() []Turn {
	entries, err := os.ReadDir(k.dir)
	if err != nil {
		return nil
	}

	turns := []Turn{}
	latest := time.Time{}

	for _, entry := range entries {
		session, isTranscript := strings.CutSuffix(entry.Name(), transcripts)
		if !isTranscript || !uuid.MatchString(session) || !entry.Type().IsRegular() || (k.only != "" && session != k.only) {
			continue
		}

		info, err := entry.Info()
		if err != nil || info.ModTime().Before(k.since) {
			continue
		}

		if info.ModTime().After(latest) {
			latest, k.now = info.ModTime(), session
		}

		if k.files[session] == nil {
			k.files[session] = &reading{}
		}

		turns = append(turns, k.files[session].read(filepath.Join(k.dir, entry.Name()), session)...)
	}

	return turns
}

func (r *reading) read(path, session string) []Turn {
	opened, err := os.Open(path)
	if err != nil {
		return nil
	}
	defer opened.Close()

	if _, err := opened.Seek(r.offset, io.SeekStart); err != nil {
		return nil
	}

	added, err := io.ReadAll(io.LimitReader(opened, mostRead))
	if err != nil {
		return nil
	}

	end := bytes.LastIndexByte(added, '\n') + 1
	r.offset += int64(end)

	turns := []Turn{}
	for raw := range bytes.Lines(added[:end]) {
		var held line
		if json.Unmarshal(raw, &held) != nil {
			continue
		}

		if turn, done := r.take(held); done {
			turn.Session = session
			turns = append(turns, turn)
		}
	}

	return turns
}

func (r *reading) take(held line) (Turn, bool) {
	if held.Side || held.Meta || held.Failed {
		return Turn{}, false
	}

	text := words(held.Message.Content)

	switch held.Type {
	case "user":
		if text != "" {
			r.turn, r.message = Turn{}, ""

			if !slices.ContainsFunc(unasked, func(mark string) bool { return strings.HasPrefix(text, mark) }) {
				r.turn = Turn{ID: held.UUID, Question: cut(text)}
			}
		}
	case "assistant":
		if r.turn.ID == "" || text == "" || held.Message.Stop != "end_turn" {
			return Turn{}, false
		}

		if r.message == held.Message.ID && r.message != "" {
			text = r.turn.Said + "\n\n" + text
		}

		r.message, r.turn.Said = held.Message.ID, cut(text)

		return r.turn, true
	}

	return Turn{}, false
}

func words(content json.RawMessage) string {
	var whole string
	if json.Unmarshal(content, &whole) == nil {
		return strings.TrimSpace(whole)
	}

	var blocks []struct {
		Type string `json:"type"`
		Text string `json:"text"`
	}
	if json.Unmarshal(content, &blocks) != nil {
		return ""
	}

	held := []string{}
	for _, block := range blocks {
		if block.Type == "text" {
			held = append(held, block.Text)
		}
	}

	return strings.TrimSpace(strings.Join(held, "\n\n"))
}

func cut(text string) string {
	if len(text) <= mostSaid {
		return text
	}

	return strings.ToValidUTF8(text[:mostSaid], "")
}
