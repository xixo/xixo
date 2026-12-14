package rich

import (
	"bytes"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/xixo/xixo/link/internal/extract"
)

const (
	VoiceMemosDatabase = "CloudRecordings.db"
	VoiceMemosDigest   = "spoken by Voice Memos"
	coreDataEpoch      = 978307200
	mostMoov           = 64 << 20
	sentenceGap        = 2.0
)

var (
	transcriptSentinel = []byte(`{"attributedString":`)
	memoRecordedAs     = "2006-01-02T15:04:05Z07:00"
)

type Memo struct {
	Title      string  `json:"title,omitempty"`
	Folder     string  `json:"folder,omitempty"`
	RecordedAt string  `json:"recorded_at,omitempty"`
	Duration   float64 `json:"duration,omitempty"`
	Deleted    bool    `json:"deleted"`
}

func memoed(ctx context.Context, in extract.Input, out *extract.Output, probe *Probe) bool {
	memo, err := voiceMemo(ctx, in)
	if err != nil {
		out.Fail("memo", err)
	} else if memo != nil {
		out.Set("memo", memo)

		if memo.Title != "" {
			probe.Tags["title"] = memo.Title
		}

		if memo.RecordedAt != "" && probe.Tags["date"] == "" {
			probe.Tags["date"] = memo.RecordedAt
		}
	}

	if in.Skipped("transcript") {
		return false
	}

	said, err := spoken(in.Path)
	if err != nil || said == "" {
		return false
	}

	out.Set("transcript", out.Capped(said))
	out.Steps["transcript"] = extract.Step{Result: out.Steps["transcript"].Result, Digest: VoiceMemosDigest}

	return true
}

func voiceMemo(ctx context.Context, in extract.Input) (*Memo, error) {
	real, err := filepath.EvalSymlinks(in.Path)
	if err != nil {
		return nil, nil
	}

	database := filepath.Join(filepath.Dir(real), VoiceMemosDatabase)
	if _, err := os.Stat(database); err != nil {
		return nil, nil
	}

	if !extract.Present("sqlite3") {
		return nil, errors.New("reading the Voice Memos database needs sqlite3, which this machine lacks")
	}

	copied := filepath.Join(in.Work, "memos.db")

	for _, suffix := range []string{"", "-wal", "-shm"} {
		if err := copyFile(database+suffix, copied+suffix); err != nil && suffix == "" {
			return nil, fmt.Errorf("the Voice Memos database could not be read: %w", err)
		}
	}

	name := strings.ReplaceAll(filepath.Base(real), "'", "''")
	query := fmt.Sprintf(`SELECT r.ZENCRYPTEDTITLE AS encrypted, r.ZCUSTOMLABEL AS label, r.ZDATE AS at, r.ZDURATION AS duration,
		r.ZEVICTIONDATE AS evicted, r.ZFOLDER AS folder FROM ZCLOUDRECORDING r
		WHERE r.ZPATH = '%[1]s' OR substr(r.ZPATH, -%[2]d) = '/%[1]s' LIMIT 1`, name, len(name)+1)

	var rows []struct {
		Encrypted *string  `json:"encrypted"`
		Label     *string  `json:"label"`
		At        *float64 `json:"at"`
		Duration  *float64 `json:"duration"`
		Evicted   *float64 `json:"evicted"`
		Folder    *int64   `json:"folder"`
	}

	if err := askSQLite(ctx, in, copied, query, &rows); err != nil {
		return nil, err
	}

	if len(rows) == 0 {
		return &Memo{}, nil
	}

	row := rows[0]
	memo := &Memo{Deleted: row.Evicted != nil}

	for _, title := range []*string{row.Encrypted, row.Label} {
		if title != nil && strings.TrimSpace(*title) != "" {
			memo.Title = extract.Truncate(extract.Squish(*title), 200)

			break
		}
	}

	if row.At != nil {
		memo.RecordedAt = time.Unix(int64(*row.At)+coreDataEpoch, 0).UTC().Format(memoRecordedAs)
	}

	if row.Duration != nil && finite(*row.Duration) && *row.Duration > 0 {
		memo.Duration = round(*row.Duration, 2)
	}

	if row.Folder != nil {
		var folders []struct {
			Name *string `json:"name"`
		}

		named := fmt.Sprintf("SELECT ZENCRYPTEDNAME AS name FROM ZFOLDER WHERE Z_PK = %d LIMIT 1", *row.Folder)
		if err := askSQLite(ctx, in, copied, named, &folders); err == nil && len(folders) == 1 && folders[0].Name != nil {
			memo.Folder = extract.Truncate(extract.Squish(*folders[0].Name), 200)
		}
	}

	return memo, nil
}

func askSQLite(ctx context.Context, in extract.Input, database, query string, into any) error {
	said, err := in.Run.Run(ctx, probeTime, "sqlite3", "-json", "-bail", database, query)
	if err != nil {
		return fmt.Errorf("the Voice Memos database could not be read: %w", err)
	}

	if len(bytes.TrimSpace(said)) == 0 {
		return nil
	}

	if err := json.Unmarshal(said, into); err != nil {
		return fmt.Errorf("the Voice Memos database answered something unreadable: %w", err)
	}

	return nil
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

type nativeTranscript struct {
	AttributedString struct {
		Runs           []json.RawMessage `json:"runs"`
		AttributeTable []struct {
			TimeRange []float64 `json:"timeRange"`
		} `json:"attributeTable"`
	} `json:"attributedString"`
}

func spoken(path string) (string, error) {
	moov, err := movieAtom(path)
	if err != nil || moov == nil {
		return "", err
	}

	from := 0

	for {
		at := bytes.Index(moov[from:], transcriptSentinel)
		if at < 0 {
			return "", nil
		}

		var held nativeTranscript

		decoder := json.NewDecoder(bytes.NewReader(moov[from+at:]))
		if err := decoder.Decode(&held); err == nil && len(held.AttributedString.Runs) > 0 {
			return spokenLines(held), nil
		}

		from += at + len(transcriptSentinel)
	}
}

func spokenLines(held nativeTranscript) string {
	runs := held.AttributedString.Runs
	table := held.AttributedString.AttributeTable
	var lines []string
	var line strings.Builder
	start, last := -1.0, -1.0

	flush := func() {
		if said := strings.TrimSpace(line.String()); said != "" {
			lines = append(lines, fmt.Sprintf("[%s] %s", stamped(max(start, 0)), said))
		}

		line.Reset()
		start = -1
	}

	for at := 0; at < len(runs); at += 2 {
		var word string
		if json.Unmarshal(runs[at], &word) != nil {
			continue
		}

		from, to := -1.0, -1.0

		if at+1 < len(runs) {
			var index int
			if json.Unmarshal(runs[at+1], &index) == nil && index >= 0 && index < len(table) && len(table[index].TimeRange) == 2 {
				from, to = table[index].TimeRange[0], table[index].TimeRange[1]
			}
		}

		if line.Len() > 0 && from >= 0 && last >= 0 && from-last > sentenceGap {
			flush()
		}

		if start < 0 {
			start = from
		}

		line.WriteString(word)

		if to >= 0 {
			last = to
		}

		if trimmed := strings.TrimSpace(word); strings.HasSuffix(trimmed, ".") || strings.HasSuffix(trimmed, "?") || strings.HasSuffix(trimmed, "!") {
			flush()
		}
	}

	flush()

	return strings.Join(lines, "\n")
}

func movieAtom(path string) ([]byte, error) {
	file, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer file.Close()

	info, err := file.Stat()
	if err != nil {
		return nil, err
	}

	var offset int64
	header := make([]byte, 16)

	for offset+8 <= info.Size() {
		if _, err := file.ReadAt(header[:8], offset); err != nil {
			return nil, nil
		}

		size := int64(binary.BigEndian.Uint32(header[:4]))
		kind := string(header[4:8])
		head := int64(8)

		switch size {
		case 0:
			size = info.Size() - offset
		case 1:
			if _, err := file.ReadAt(header[8:16], offset+8); err != nil {
				return nil, nil
			}

			size = int64(binary.BigEndian.Uint64(header[8:16]))
			head = 16
		}

		if size < head {
			return nil, nil
		}

		if kind == "moov" {
			moov := make([]byte, min(size-head, mostMoov))
			read, err := file.ReadAt(moov, offset+head)
			if err != nil && err != io.EOF {
				return nil, err
			}

			return moov[:read], nil
		}

		offset += size
	}

	return nil, nil
}
