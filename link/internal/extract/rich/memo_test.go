package rich

import (
	"context"
	"encoding/binary"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"

	"github.com/xixo/xixo/link/internal/extract"
)

func box(kind string, body []byte) []byte {
	held := make([]byte, 8+len(body))
	binary.BigEndian.PutUint32(held[:4], uint32(8+len(body)))
	copy(held[4:8], kind)
	copy(held[8:], body)

	return held
}

func recordingWithTranscript(t *testing.T, transcript string) string {
	t.Helper()

	tsrp := box("tsrp", append([]byte{0, 0, 0, 0}, transcript...))
	udta := box("udta", tsrp)
	moov := box("moov", append(box("mvhd", make([]byte, 100)), udta...))
	mdat := box("mdat", []byte("not really audio"))
	ftyp := box("ftyp", []byte("M4A \x00\x00\x00\x00M4A mp42isom"))

	path := filepath.Join(t.TempDir(), "20261213 091422-1A2B3C4D.m4a")
	if err := os.WriteFile(path, append(append(ftyp, moov...), mdat...), 0o600); err != nil {
		t.Fatal(err)
	}

	return path
}

const nativeTranscriptSample = `{"attributedString":{"runs":["Okay, ",0,"garden ",1,"plan. ",2,"Order ",3,"seed.",4],` +
	`"attributeTable":[{"timeRange":[0.2,0.6]},{"timeRange":[0.7,1.1]},{"timeRange":[1.2,1.8]},{"timeRange":[5.0,5.3]},{"timeRange":[5.4,5.9]}]},` +
	`"locale":{"identifier":"en-US"}}`

func TestAVoiceMemoCarriesItsOwnTranscript(t *testing.T) {
	path := recordingWithTranscript(t, nativeTranscriptSample)

	said, err := spoken(path)
	if err != nil {
		t.Fatal(err)
	}

	if said != "[00:00:00] Okay, garden plan.\n[00:00:05] Order seed." {
		t.Fatalf("heard %q", said)
	}
}

func TestARecordingWithoutATranscriptSaysNothing(t *testing.T) {
	path := recordingWithTranscript(t, `{"nothing":"here"}`)

	said, err := spoken(path)
	if err != nil || said != "" {
		t.Fatalf("heard %q, %v", said, err)
	}

	plain := filepath.Join(t.TempDir(), "plain.m4a")
	if err := os.WriteFile(plain, []byte("not an mp4 at all"), 0o600); err != nil {
		t.Fatal(err)
	}

	if said, err := spoken(plain); err != nil || said != "" {
		t.Fatalf("heard %q, %v from a file that is no recording", said, err)
	}
}

func TestATranscriptBreaksALineAtAPauseEvenWithoutAFullStop(t *testing.T) {
	path := recordingWithTranscript(t, `{"attributedString":{"runs":["one ",0,"two ",1,"three",2],`+
		`"attributeTable":[{"timeRange":[0,0.5]},{"timeRange":[0.6,1]},{"timeRange":[9,9.5]}]}}`)

	said, err := spoken(path)
	if err != nil || said != "[00:00:00] one two\n[00:00:09] three" {
		t.Fatalf("heard %q, %v", said, err)
	}
}

func TestTheVoiceMemosDatabaseNamesTheRecording(t *testing.T) {
	needs(t, "sqlite3")

	dir := t.TempDir()
	database := filepath.Join(dir, VoiceMemosDatabase)
	schema := `CREATE TABLE ZFOLDER (Z_PK INTEGER PRIMARY KEY, ZENCRYPTEDNAME TEXT);
		CREATE TABLE ZCLOUDRECORDING (Z_PK INTEGER PRIMARY KEY, ZDATE REAL, ZDURATION REAL, ZEVICTIONDATE REAL,
			ZFOLDER INTEGER, ZCUSTOMLABEL TEXT, ZENCRYPTEDTITLE TEXT, ZPATH TEXT);
		INSERT INTO ZFOLDER VALUES (3, 'Garden');
		INSERT INTO ZCLOUDRECORDING VALUES (1, 787741662.5, 156.4, NULL, 3, 'New Recording 14', 'Garden plan for the spring', '20261213 091422-1A2B3C4D.m4a');
		INSERT INTO ZCLOUDRECORDING VALUES (2, 787741000, 12, 787800000, NULL, 'New Recording 15', NULL, '/Recordings/20261213 081000-FFFFFFFF.m4a');`
	if out, err := exec.Command("sqlite3", database, schema).CombinedOutput(); err != nil {
		t.Fatalf("sqlite3: %v %s", err, out)
	}

	recording := filepath.Join(dir, "20261213 091422-1A2B3C4D.m4a")
	deleted := filepath.Join(dir, "20261213 081000-FFFFFFFF.m4a")
	stranger := filepath.Join(dir, "stranger.m4a")

	for _, path := range []string{recording, deleted, stranger} {
		if err := os.WriteFile(path, []byte("audio"), 0o600); err != nil {
			t.Fatal(err)
		}
	}

	in := extract.Input{Work: t.TempDir(), Run: extract.Limited{}}
	ctx := context.Background()

	in.Path = recording
	memo, err := voiceMemo(ctx, in)
	if err != nil {
		t.Fatal(err)
	}

	if memo.Title != "Garden plan for the spring" || memo.Folder != "Garden" || memo.Deleted || memo.Duration != 156.4 {
		t.Fatalf("memo %+v", memo)
	}

	if memo.RecordedAt != "2025-12-18T09:07:42Z" {
		t.Fatalf("recorded at %s", memo.RecordedAt)
	}

	in.Path = deleted
	if memo, err = voiceMemo(ctx, in); err != nil || !memo.Deleted || memo.Title != "New Recording 15" || memo.Folder != "" {
		t.Fatalf("a deleted memo read as %+v, %v", memo, err)
	}

	in.Path = stranger
	if memo, err = voiceMemo(ctx, in); err != nil || memo == nil || memo.Title != "" {
		t.Fatalf("a file the database does not know read as %+v, %v", memo, err)
	}

	in.Path = filepath.Join(t.TempDir(), "elsewhere.m4a")
	if memo, err = voiceMemo(ctx, in); err != nil || memo != nil {
		t.Fatalf("a recording outside Voice Memos read as %+v, %v", memo, err)
	}
}

func TestAMemoWithItsOwnTranscriptIsNotSentForHearing(t *testing.T) {
	path := recordingWithTranscript(t, nativeTranscriptSample)
	out := &extract.Output{}
	probe := &Probe{Tags: map[string]string{}}

	if !memoed(context.Background(), extract.Input{Path: path, Work: t.TempDir(), Run: extract.Limited{}}, out, probe) {
		t.Fatal("the memo's own transcript was not kept")
	}

	step := out.Steps["transcript"]
	if step.Digest != VoiceMemosDigest || !strings.HasPrefix(step.Result.(string), "[00:00:00] Okay") {
		t.Fatalf("transcript %+v", step)
	}

	if _, held := out.Steps["memo"]; held {
		t.Fatal("a recording outside the Voice Memos folder is no memo")
	}
}
