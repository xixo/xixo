package phone

import (
	"context"
	"encoding/hex"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/xixo/xixo/link/internal/extract"
)

func at(day, hour, minute int) time.Time {
	return time.Date(2026, 12, day, hour, minute, 0, 0, time.UTC)
}

func TestAConversationIsWrittenByMonthInTheOrderItWasSaid(t *testing.T) {
	files := Conversations([]Message{
		{ID: 2, Chat: "one", With: "+15550100", From: "+15550100", At: at(20, 14, 5), Text: "Running late\nby ten minutes"},
		{ID: 1, Chat: "one", With: "+15550100", Mine: true, At: at(20, 14, 3), Text: "Where are you?"},
		{ID: 3, Chat: "one", With: "+15550100", Mine: true, At: at(21, 9, 0), Attachments: 2, Edited: true},
		{ID: 4, Chat: "one", With: "+15550100", From: "+15550100", At: time.Date(2027, 1, 2, 8, 0, 0, 0, time.UTC), Text: "Happy new year"},
		{ID: 5, Chat: "one", With: "+15550100", From: "+15550100", At: at(22, 9, 0), Text: "taken back", Unsent: true},
	}, time.UTC)

	folder := "+15550100 " + marked("one")
	december := files[folder+"/+15550100 2026-12.md"]

	wanted := "# Messages with +15550100, December 2026\n\n## Sunday, December 20, 2026\n\n" +
		"- 14:03 Me: Where are you?\n- 14:05 +15550100: Running late\n  by ten minutes\n\n" +
		"## Monday, December 21, 2026\n\n- 09:00 Me: (2 attachments) (edited)\n"
	if december != wanted {
		t.Errorf("December was written as:\n%s\nwanted:\n%s", december, wanted)
	}

	if january := files[folder+"/+15550100 2027-01.md"]; !strings.Contains(january, "Happy new year") || len(files) != 2 {
		t.Errorf("January was written as %q among %d files", january, len(files))
	}
}

func TestGroupsAreNamedAndShortCodesAreLeftOut(t *testing.T) {
	files := Conversations([]Message{
		{ID: 1, Chat: "club", ChatName: "Garden: club", With: "chat99", From: "+15550100", At: at(1, 8, 0), Text: "Bring gloves"},
		{ID: 2, Chat: "trio", With: "chat7", From: "bea@example.com", At: at(1, 8, 0), Text: "Hi"},
		{ID: 3, Chat: "trio", With: "chat7", From: "+15550100", At: at(1, 8, 1), Text: "Hello"},
		{ID: 4, Chat: "code", With: "246810", From: "246810", At: at(1, 8, 2), Text: "Your code is 123456"},
	}, time.UTC)

	if len(files) != 2 {
		t.Fatalf("wrote %d files, wanted the group and the trio: %v", len(files), files)
	}

	if text := files["Garden_ club "+marked("club")+"/Garden_ club 2026-12.md"]; !strings.HasPrefix(text, "# Messages with Garden: club, December 2026") {
		t.Errorf("the named group was written as %q", text)
	}

	trio := "+15550100, bea@example.com"
	if text := files[trio+" "+marked("trio")+"/"+trio+" 2026-12.md"]; !strings.Contains(text, "- 08:00 bea@example.com: Hi") {
		t.Errorf("the unnamed group was written as %q in %v", text, files)
	}
}

func TestCallsAreWrittenByMonthInPlainWords(t *testing.T) {
	files := CallLogs([]Call{
		{ID: 1, With: "+15550100", Name: "Ada", At: at(20, 9, 30), Seconds: 125.4, Outgoing: true, Answered: true, Kind: "phone"},
		{ID: 2, With: "+15550100", At: at(20, 10, 0), Kind: "facetime video"},
		{ID: 3, At: at(21, 11, 0), Seconds: 3700, Answered: true, Kind: "phone"},
		{ID: 4, With: "+15550111", At: at(21, 12, 0), Outgoing: true, Kind: "facetime audio"},
	}, time.UTC)

	wanted := "# Calls, December 2026\n\n## Sunday, December 20, 2026\n\n" +
		"- 09:30 Call to Ada (+15550100), 2 min 5 s\n- 10:00 Missed FaceTime video call from +15550100\n\n" +
		"## Monday, December 21, 2026\n\n- 11:00 Call from an unknown number, 1 h 1 min\n- 12:00 Unanswered FaceTime audio call to +15550111\n"
	if got := files["Calls 2026-12.md"]; got != wanted || len(files) != 1 {
		t.Errorf("the calls were written as:\n%s\nwanted:\n%s", got, wanted)
	}
}

func TestKeepingWritesOnlyWhatChangedAndRemovesWhatIsGone(t *testing.T) {
	home, out := t.TempDir(), t.TempDir()
	stamp := (at(20, 14, 3).Unix() - appleEpoch) * 1_000_000_000
	script := messagesSchema + fmt.Sprintf(`
INSERT INTO message VALUES (1, 'a', 'Running late', NULL, 1, %[1]d, 0, 'iMessage', 0, 0, 0);
INSERT INTO message VALUES (2, 'b', NULL, x'%[2]s', 0, %[1]d, 1, 'iMessage', 0, 0, 0);
INSERT INTO message VALUES (3, 'c', 'Bring gloves', NULL, 1, %[1]d, 0, 'iMessage', 0, 0, 0);
INSERT INTO chat_message_join VALUES (1, 1), (1, 2), (2, 3);
`, stamp, hex.EncodeToString(typed("No rush")))

	database := made(t, "chat.db", script)
	held := filepath.Join(home, MessagesDatabase)

	if err := os.MkdirAll(filepath.Dir(held), 0o700); err != nil {
		t.Fatal(err)
	}

	if err := copyFile(database, held); err != nil {
		t.Fatal(err)
	}

	work := t.TempDir()
	run := extract.Runner(extract.Limited{})

	if confine, err := extract.Sandbox(); err == nil {
		run = extract.Within(extract.Limited{Confine: confine}, work, 1<<30)
	}

	keeper := Keeper{Home: home, Out: out, Work: work, Run: run, Zone: time.UTC}

	if changed, err := keeper.Messages(context.Background()); err != nil || changed != 2 {
		t.Fatalf("the first pass changed %d files: %v", changed, err)
	}

	direct := filepath.Join(out, MessagesFolder, "+15550100 "+marked("iMessage;-;+15550100"), "+15550100 2026-12.md")
	if text, err := os.ReadFile(direct); err != nil || !strings.Contains(string(text), "Me: No rush") {
		t.Fatalf("the conversation was written as %q: %v", text, err)
	}

	if changed, err := keeper.Messages(context.Background()); err != nil || changed != 0 {
		t.Errorf("a second pass with nothing new changed %d files: %v", changed, err)
	}

	if out, err := execSQL(held, "DELETE FROM message WHERE ROWID = 3; UPDATE message SET text = 'Running very late' WHERE ROWID = 1;"); err != nil {
		t.Fatalf("sqlite3: %v %s", err, out)
	}

	if changed, err := keeper.Messages(context.Background()); err != nil || changed != 2 {
		t.Errorf("an edit and a deleted conversation changed %d files: %v", changed, err)
	}

	if text, _ := os.ReadFile(direct); !strings.Contains(string(text), "Running very late") {
		t.Errorf("the edit was not written: %q", text)
	}

	if left, _ := filepath.Glob(filepath.Join(out, MessagesFolder, "*")); len(left) != 1 {
		t.Errorf("the deleted conversation left %v", left)
	}

	if err := keeper.Forget(MessagesFolder); err != nil {
		t.Fatal(err)
	}

	if _, err := os.Stat(filepath.Join(out, MessagesFolder)); !os.IsNotExist(err) {
		t.Errorf("forgetting left the folder: %v", err)
	}
}
