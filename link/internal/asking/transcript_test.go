package asking

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestATranscriptGivesEachFinishedTurnOnce(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "11111111-1111-4111-8111-111111111111.jsonl")
	held := &kept{dir: dir, since: time.Now().Add(-time.Minute), files: map[string]*reading{}}

	append := func(lines ...string) {
		opened, err := os.OpenFile(path, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o600)
		if err != nil {
			t.Fatal(err)
		}
		defer opened.Close()

		if _, err := opened.WriteString(strings.Join(lines, "\n")); err != nil {
			t.Fatal(err)
		}
	}

	append(
		`{"type":"user","uuid":"a","isMeta":true,"message":{"content":"a hint"}}`,
		`{"type":"user","uuid":"b","message":{"content":"<command-name>/mcp</command-name>"}}`,
		`{"type":"assistant","message":{"id":"m0","stop_reason":"end_turn","content":[{"type":"text","text":"No one asked."}]}}`,
		`{"type":"user","uuid":"c","message":{"content":[{"type":"text","text":"What broke?"}]}}`,
		`not json`,
		`{"type":"assistant","message":{"id":"m1","stop_reason":"tool_use","content":[{"type":"text","text":"Looking."}]}}`,
		`{"type":"user","uuid":"d","message":{"content":[{"type":"tool_result","content":"rows"}]}}`,
		`{"type":"assistant","isSidechain":true,"message":{"id":"m2","stop_reason":"end_turn","content":[{"type":"text","text":"Aside."}]}}`,
		`{"type":"assistant","message":{"id":"m3","stop_reason":"end_turn","content":[{"type":"thinking","thinking":"Hm."}]}}`,
		`{"type":"assistant","message":{"id":"m3","stop_reason":"end_turn","content":[{"type":"text","text":"The pump."}]}}`,
		`{"type":"assistant","message":{"id":"m3","stop_reason":"end_tu`,
	)

	turns := held.fresh()
	if len(turns) != 1 || turns[0].ID != "c" || turns[0].Question != "What broke?" || turns[0].Said != "The pump." {
		t.Fatalf("turns %+v", turns)
	}

	append(`rn","content":[{"type":"text","text":"Replace it."}]}}`, ``)

	turns = held.fresh()
	if len(turns) != 1 || turns[0].ID != "c" || turns[0].Said != "The pump.\n\nReplace it." {
		t.Fatalf("turns %+v", turns)
	}

	if again := held.fresh(); len(again) != 0 {
		t.Errorf("told again %+v", again)
	}
}
