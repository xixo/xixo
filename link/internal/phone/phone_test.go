package phone

import (
	"context"
	"encoding/hex"
	"fmt"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/xixo/xixo/link/internal/extract"
)

const messagesSchema = `
CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT);
CREATE TABLE chat (ROWID INTEGER PRIMARY KEY, guid TEXT, chat_identifier TEXT, display_name TEXT);
CREATE TABLE message (ROWID INTEGER PRIMARY KEY, guid TEXT, text TEXT, attributedBody BLOB, handle_id INTEGER, date INTEGER,
  is_from_me INTEGER, service TEXT, date_edited INTEGER, date_retracted INTEGER, associated_message_type INTEGER);
CREATE TABLE chat_message_join (chat_id INTEGER, message_id INTEGER);
CREATE TABLE attachment (ROWID INTEGER PRIMARY KEY, filename TEXT);
CREATE TABLE message_attachment_join (message_id INTEGER, attachment_id INTEGER);
INSERT INTO handle VALUES (1, '+15550100');
INSERT INTO chat VALUES (1, 'iMessage;-;+15550100', '+15550100', NULL), (2, 'iMessage;+;chat99', 'chat99', 'Garden club');
`

const callsSchema = `
CREATE TABLE ZCALLRECORD (Z_PK INTEGER PRIMARY KEY, ZADDRESS BLOB, ZNAME TEXT, ZDATE REAL, ZDURATION REAL,
  ZORIGINATED INTEGER, ZANSWERED INTEGER, ZCALLTYPE INTEGER);
`

func made(t *testing.T, name, script string) string {
	t.Helper()

	if _, err := exec.LookPath("sqlite3"); err != nil {
		t.Skip("sqlite3 is not installed")
	}

	database := filepath.Join(t.TempDir(), name)
	if out, err := exec.Command("sqlite3", database, script).CombinedOutput(); err != nil {
		t.Fatalf("sqlite3: %v %s", err, out)
	}

	return database
}

func typed(text string) []byte {
	length := []byte{byte(len(text))}
	if len(text) > 127 {
		length = []byte{0x81, byte(len(text)), byte(len(text) >> 8)}
	}

	held := append([]byte("\x04\x0bstreamtyped\x81\xe8\x03\x84\x01@\x84\x84\x84\x12NSAttributedString\x00\x84\x84\x08NSObject\x00\x85\x92\x84\x84\x84\x08NSString\x01\x94\x84\x01+"), length...)

	return append(append(held, text...), 0x86, 0x84, 0x02, 'i', 'I')
}

func TestTypedReadsTheTextOfAnArchivedMessage(t *testing.T) {
	long := strings.Repeat("a long message, ", 20)

	for _, text := range []string{"See you at 6", "café ☕ at noon", long} {
		if got := Typed(typed(text)); got != strings.TrimSpace(text) {
			t.Errorf("Typed read %q, wanted %q", got, text)
		}
	}

	for _, broken := range [][]byte{nil, []byte("streamtyped"), []byte("NSString\x01\x94\x84\x01+\x40short"), []byte("NSString\x01\x94\x84\x01+\x02\xff\xfe")} {
		if got := Typed(broken); got != "" {
			t.Errorf("Typed read %q from a broken archive", got)
		}
	}
}

func TestMessagesAreReadWithTheirChatSenderAndTime(t *testing.T) {
	at := time.Date(2026, 12, 20, 14, 3, 0, 0, time.UTC)
	stamp := (at.Unix() - appleEpoch) * 1_000_000_000
	database := made(t, "chat.db", messagesSchema+fmt.Sprintf(`
INSERT INTO message VALUES (1, 'a', 'Running late', NULL, 1, %[1]d, 0, 'iMessage', 0, 0, 0);
INSERT INTO message VALUES (2, 'b', NULL, x'%[2]s', 0, %[1]d, 1, 'iMessage', 5, 0, 0);
INSERT INTO message VALUES (3, 'c', 'Loved it', NULL, 1, %[1]d, 0, 'iMessage', 0, 0, 2000);
INSERT INTO message VALUES (4, 'd', NULL, NULL, 1, %[1]d, 0, 'SMS', 0, 9, 0);
INSERT INTO message VALUES (5, 'e', 'Bring gloves', NULL, 1, %[3]d, 0, 'iMessage', 0, 0, 0);
INSERT INTO chat_message_join VALUES (1, 1), (1, 2), (1, 3), (1, 4), (2, 5);
INSERT INTO attachment VALUES (1, '~/Library/Messages/Attachments/a.jpg');
INSERT INTO message_attachment_join VALUES (4, 1);
`, stamp, hex.EncodeToString(typed("No rush")), at.Unix()-appleEpoch))

	found, err := Messages(context.Background(), extract.Limited{}, database, t.TempDir(), 0)
	if err != nil {
		t.Fatal(err)
	}

	if len(found) != 4 {
		t.Fatalf("read %d messages, wanted 4 with the reaction left out: %+v", len(found), found)
	}

	first, second, unsent, group := found[0], found[1], found[2], found[3]

	if first.Text != "Running late" || first.From != "+15550100" || first.Mine || !first.At.Equal(at) || first.With != "+15550100" {
		t.Errorf("the first message was read as %+v", first)
	}

	if second.Text != "No rush" || !second.Mine || !second.Edited {
		t.Errorf("the archived message was read as %+v", second)
	}

	if !unsent.Unsent || unsent.Text != "" || unsent.Attachments != 1 || unsent.Service != "SMS" {
		t.Errorf("the unsent message was read as %+v", unsent)
	}

	if group.ChatName != "Garden club" || group.Chat != "iMessage;+;chat99" || !group.At.Equal(at) {
		t.Errorf("the group message was read as %+v", group)
	}

	later, err := Messages(context.Background(), extract.Limited{}, database, t.TempDir(), 4)
	if err != nil || len(later) != 1 || later[0].ID != 5 {
		t.Errorf("reading after message 4 gave %+v, %v", later, err)
	}
}

func TestCallsAreReadWithWhoWhenAndWhetherTheyWereMissed(t *testing.T) {
	at := time.Date(2026, 12, 20, 9, 30, 0, 0, time.UTC)
	database := made(t, "CallHistory.storedata", callsSchema+fmt.Sprintf(`
INSERT INTO ZCALLRECORD VALUES (1, x'%[2]s', 'Ada', %[1]d, 125.5, 1, 1, 1);
INSERT INTO ZCALLRECORD VALUES (2, x'%[2]s', NULL, %[1]d, 0, 0, 0, 8);
INSERT INTO ZCALLRECORD VALUES (3, x'00ff10fe', NULL, %[1]d, 12, 0, 1, 16);
`, at.Unix()-appleEpoch, hex.EncodeToString([]byte("+15550100"))))

	found, err := Calls(context.Background(), extract.Limited{}, database, t.TempDir(), 0)
	if err != nil {
		t.Fatal(err)
	}

	if len(found) != 3 {
		t.Fatalf("read %d calls, wanted 3", len(found))
	}

	if out := found[0]; out.With != "+15550100" || out.Name != "Ada" || !out.At.Equal(at) || out.Seconds != 125.5 || !out.Outgoing || out.Missed() || out.Kind != "phone" {
		t.Errorf("the outgoing call was read as %+v", out)
	}

	if missed := found[1]; !missed.Missed() || missed.Kind != "facetime video" {
		t.Errorf("the missed call was read as %+v", missed)
	}

	if hidden := found[2]; hidden.With != "" || hidden.Kind != "facetime audio" || hidden.Missed() {
		t.Errorf("the call with an unreadable address was read as %+v", hidden)
	}
}

func TestAMissingDatabaseIsNamed(t *testing.T) {
	if _, err := exec.LookPath("sqlite3"); err != nil {
		t.Skip("sqlite3 is not installed")
	}

	_, err := Messages(context.Background(), extract.Limited{}, filepath.Join(t.TempDir(), "chat.db"), t.TempDir(), 0)
	if err == nil || !strings.Contains(err.Error(), "chat.db could not be read") {
		t.Errorf("a missing database gave %v", err)
	}
}

func execSQL(database, script string) ([]byte, error) {
	return exec.Command("sqlite3", database, script).CombinedOutput()
}
