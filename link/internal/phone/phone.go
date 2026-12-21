package phone

import (
	"bytes"
	"context"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/xixo/xixo/link/internal/extract"
)

const (
	MessagesDatabase = "Library/Messages/chat.db"
	CallsDatabase    = "Library/Application Support/CallHistoryDB/CallHistory.storedata"
	MostRead         = 5000
	ReadIn           = 2 * time.Minute
	appleEpoch       = 978307200
	nanoseconds      = 100_000_000_000
	phoneCall        = 1
	faceTimeVideo    = 8
	faceTimeAudio    = 16
)

var ErrNoSQLite = errors.New("reading Messages and call history needs sqlite3, which this machine lacks")

type Message struct {
	ID          int64     `json:"id"`
	Chat        string    `json:"chat"`
	ChatName    string    `json:"chat_name,omitempty"`
	With        string    `json:"with,omitempty"`
	From        string    `json:"from,omitempty"`
	Mine        bool      `json:"mine"`
	At          time.Time `json:"at"`
	Text        string    `json:"text,omitempty"`
	Service     string    `json:"service,omitempty"`
	Edited      bool      `json:"edited,omitempty"`
	Unsent      bool      `json:"unsent,omitempty"`
	Attachments int       `json:"attachments,omitempty"`
}

type Call struct {
	ID       int64     `json:"id"`
	With     string    `json:"with,omitempty"`
	Name     string    `json:"name,omitempty"`
	At       time.Time `json:"at"`
	Seconds  float64   `json:"seconds"`
	Outgoing bool      `json:"outgoing"`
	Answered bool      `json:"answered"`
	Kind     string    `json:"kind"`
}

func (c Call) Missed() bool {
	return !c.Outgoing && !c.Answered
}

func Messages(ctx context.Context, run extract.Runner, database, work string, after int64) ([]Message, error) {
	query := fmt.Sprintf(`SELECT m.ROWID AS id, m.text AS text, hex(m.attributedBody) AS body, m.date AS at,
		m.is_from_me AS mine, m.service AS service, h.id AS sender, c.guid AS chat, c.chat_identifier AS with_whom,
		c.display_name AS chat_name, m.date_edited AS edited, m.date_retracted AS unsent,
		m.associated_message_type AS reaction, (SELECT count(*) FROM message_attachment_join a WHERE a.message_id = m.ROWID) AS attachments
		FROM message m JOIN chat_message_join j ON j.message_id = m.ROWID JOIN chat c ON c.ROWID = j.chat_id
		LEFT JOIN handle h ON h.ROWID = m.handle_id WHERE m.ROWID > %d ORDER BY m.ROWID LIMIT %d`, after, MostRead)

	var rows []struct {
		ID          int64   `json:"id"`
		Text        *string `json:"text"`
		Body        *string `json:"body"`
		At          int64   `json:"at"`
		Mine        int     `json:"mine"`
		Service     *string `json:"service"`
		Sender      *string `json:"sender"`
		Chat        string  `json:"chat"`
		With        *string `json:"with_whom"`
		ChatName    *string `json:"chat_name"`
		Edited      *int64  `json:"edited"`
		Unsent      *int64  `json:"unsent"`
		Reaction    *int64  `json:"reaction"`
		Attachments int     `json:"attachments"`
	}

	if err := asked(ctx, run, database, work, "messages", query, &rows); err != nil {
		return nil, err
	}

	found := make([]Message, 0, len(rows))

	for _, row := range rows {
		if row.Reaction != nil && *row.Reaction != 0 {
			continue
		}

		text := said(row.Text)
		if text == "" && row.Body != nil {
			if raw, err := hex.DecodeString(*row.Body); err == nil {
				text = Typed(raw)
			}
		}

		found = append(found, Message{
			ID: row.ID, Chat: row.Chat, ChatName: said(row.ChatName), With: said(row.With), From: said(row.Sender),
			Mine: row.Mine == 1, At: when(row.At), Text: text, Service: said(row.Service),
			Edited: row.Edited != nil && *row.Edited > 0, Unsent: row.Unsent != nil && *row.Unsent > 0, Attachments: row.Attachments,
		})
	}

	return found, nil
}

func Calls(ctx context.Context, run extract.Runner, database, work string, after int64) ([]Call, error) {
	query := fmt.Sprintf(`SELECT Z_PK AS id, hex(ZADDRESS) AS address, ZNAME AS name, ZDATE AS at, ZDURATION AS seconds,
		ZORIGINATED AS outgoing, ZANSWERED AS answered, ZCALLTYPE AS kind FROM ZCALLRECORD
		WHERE Z_PK > %d ORDER BY Z_PK LIMIT %d`, after, MostRead)

	var rows []struct {
		ID       int64    `json:"id"`
		Address  *string  `json:"address"`
		Name     *string  `json:"name"`
		At       *float64 `json:"at"`
		Seconds  *float64 `json:"seconds"`
		Outgoing *int     `json:"outgoing"`
		Answered *int     `json:"answered"`
		Kind     *int     `json:"kind"`
	}

	if err := asked(ctx, run, database, work, "calls", query, &rows); err != nil {
		return nil, err
	}

	found := make([]Call, 0, len(rows))

	for _, row := range rows {
		call := Call{ID: row.ID, Name: said(row.Name), Kind: "phone"}

		if row.Address != nil {
			if raw, err := hex.DecodeString(*row.Address); err == nil {
				call.With = readable(raw)
			}
		}

		if row.At != nil {
			call.At = time.Unix(int64(*row.At)+appleEpoch, 0).UTC()
		}

		if row.Seconds != nil && *row.Seconds > 0 {
			call.Seconds = *row.Seconds
		}

		call.Outgoing = row.Outgoing != nil && *row.Outgoing == 1
		call.Answered = row.Answered != nil && *row.Answered == 1

		if row.Kind != nil {
			switch *row.Kind {
			case faceTimeVideo:
				call.Kind = "facetime video"
			case faceTimeAudio:
				call.Kind = "facetime audio"
			case phoneCall:
			default:
				call.Kind = "call"
			}
		}

		found = append(found, call)
	}

	return found, nil
}

func asked(ctx context.Context, run extract.Runner, database, work, name, query string, into any) error {
	if !extract.Present("sqlite3") {
		return ErrNoSQLite
	}

	copied := filepath.Join(work, name+".db")

	for _, suffix := range []string{"", "-wal", "-shm"} {
		if err := copyFile(database+suffix, copied+suffix); err != nil && suffix == "" {
			return fmt.Errorf("%s could not be read: %w", filepath.Base(database), err)
		}
	}

	answered, err := run.Run(ctx, ReadIn, "sqlite3", "-json", "-bail", copied, query)
	if err != nil {
		return fmt.Errorf("%s could not be queried: %w", filepath.Base(database), err)
	}

	if len(bytes.TrimSpace(answered)) == 0 {
		return nil
	}

	if err := json.Unmarshal(answered, into); err != nil {
		return fmt.Errorf("%s answered something unreadable: %w", filepath.Base(database), err)
	}

	return nil
}

func when(at int64) time.Time {
	if at > nanoseconds {
		return time.Unix(at/1_000_000_000+appleEpoch, 0).UTC()
	}

	return time.Unix(at+appleEpoch, 0).UTC()
}

func said(text *string) string {
	if text == nil {
		return ""
	}

	return strings.TrimSpace(strings.ReplaceAll(*text, "\uFFFC", ""))
}

func readable(raw []byte) string {
	if !utf8.Valid(raw) {
		return ""
	}

	text := strings.TrimSpace(string(raw))
	for _, letter := range text {
		if letter < ' ' || letter == utf8.RuneError {
			return ""
		}
	}

	return text
}

func copyFile(from, to string) error {
	source, err := os.Open(from)
	if err != nil {
		return err
	}
	defer source.Close()

	target, err := os.OpenFile(to, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o600)
	if err != nil {
		return err
	}

	if _, err := io.Copy(target, source); err != nil {
		target.Close()

		return err
	}

	return target.Close()
}
