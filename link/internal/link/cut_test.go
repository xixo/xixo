package link

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"testing"

	"github.com/xixo/xixo/link/internal/extract"
	"github.com/xixo/xixo/link/internal/folders"
)

func cutLink(t *testing.T) (*Link, string) {
	t.Helper()

	for _, program := range []string{"ffmpeg", "ffprobe"} {
		if _, err := exec.LookPath(program); err != nil {
			t.Skip(program + " is not installed")
		}
	}

	folder := t.TempDir()
	movie := filepath.Join(folder, "movie.mkv")

	made := exec.Command("ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=320x240:rate=24",
		"-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000", "-t", "20",
		"-c:v", "libx264", "-g", "96", "-keyint_min", "96", "-sc_threshold", "0", "-c:a", "ac3", movie)
	if said, err := made.CombinedOutput(); err != nil {
		t.Skipf("ffmpeg could not make a test movie: %v\n%s", err, said)
	}

	open := exec.Command("ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=320x240:rate=24",
		"-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000", "-t", "12",
		"-c:v", "libx264", "-bf", "3", "-g", "96", "-keyint_min", "96", "-sc_threshold", "0", "-x264-params", "open-gop=1",
		"-c:a", "ac3", filepath.Join(folder, "open.mkv"))
	if said, err := open.CombinedOutput(); err != nil {
		t.Skipf("ffmpeg could not make a test movie: %v\n%s", err, said)
	}

	return &Link{Folders: folders.New([]folders.Shared{{Path: folder}}), Runner: extract.Limited{}, Work: t.TempDir(), Lend: true, Chunk: ChunkSize}, folder
}

func packetTimes(t *testing.T, path, stream string) []float64 {
	t.Helper()

	said, err := exec.Command("ffprobe", "-v", "error", "-select_streams", stream,
		"-show_entries", "packet=pts_time", "-of", "csv=p=0", path).Output()
	if err != nil {
		t.Fatal(err)
	}

	times := []float64{}

	for line := range strings.Lines(string(said)) {
		at, err := strconv.ParseFloat(strings.Trim(strings.TrimSpace(line), ","), 64)
		if err == nil {
			times = append(times, at)
		}
	}

	slices.Sort(times)

	return times
}

func TestAMovieListsItsCodecsAndKeyframes(t *testing.T) {
	held, folder := cutLink(t)

	found, err := held.keyframed(context.Background(), Read{Folder: folder, Path: "movie.mkv"})
	if err != nil {
		t.Fatal(err)
	}

	if found.Video != "h264" || found.Audio != "ac3" {
		t.Fatalf("the codecs are %q and %q", found.Video, found.Audio)
	}

	if !slices.Equal(found.Keyframes, []float64{0, 4, 8, 12, 16}) {
		t.Fatalf("the keyframes are %v", found.Keyframes)
	}

	if found.Duration < 19.9 || found.Duration > 20.2 {
		t.Fatalf("the duration is %v", found.Duration)
	}
}

func TestACutHoldsExactlyItsSpanOfPictureAndSound(t *testing.T) {
	held, folder := cutLink(t)

	for _, audio := range []string{"copy", "aac"} {
		out := &bytes.Buffer{}
		if err := held.cutTo(context.Background(), Cutting{Folder: folder, Path: "movie.mkv", From: 8, To: 16, Audio: audio}, out); err != nil {
			t.Fatal(err)
		}

		segment := filepath.Join(t.TempDir(), "segment.ts")
		if err := os.WriteFile(segment, out.Bytes(), 0o600); err != nil {
			t.Fatal(err)
		}

		picture := packetTimes(t, segment, "v:0")
		if len(picture) != 8*24 || picture[0] < 8 || picture[len(picture)-1]-picture[0] >= 8 {
			t.Fatalf("with %s sound the picture holds %d frames from %v", audio, len(picture), picture[:1])
		}

		sound := packetTimes(t, segment, "a:0")
		if len(sound) == 0 || sound[0] < picture[0]-0.1 || sound[len(sound)-1] >= picture[0]+8 {
			t.Fatalf("with %s sound the sound runs from %v to %v", audio, sound[0], sound[len(sound)-1])
		}
	}
}

func TestACutKeepsFramesShownBeforeItsKeyframeWithThatKeyframe(t *testing.T) {
	held, folder := cutLink(t)

	total := 0

	for _, span := range [][2]float64{{0, 3.9995}, {3.9995, 7.9995}, {7.9995, 12}} {
		out := &bytes.Buffer{}
		if err := held.cutTo(context.Background(), Cutting{Folder: folder, Path: "open.mkv", From: span[0], To: span[1], Audio: "copy"}, out); err != nil {
			t.Fatal(err)
		}

		segment := filepath.Join(t.TempDir(), "segment.ts")
		if err := os.WriteFile(segment, out.Bytes(), 0o600); err != nil {
			t.Fatal(err)
		}

		said, err := exec.Command("ffprobe", "-v", "error", "-select_streams", "v:0",
			"-show_entries", "packet=flags", "-of", "csv=p=0", segment).Output()
		if err != nil {
			t.Fatal(err)
		}

		flags := strings.Fields(string(said))
		if len(flags) == 0 || !strings.HasPrefix(flags[0], "K") {
			t.Fatalf("the part from %v does not begin with a keyframe: %v", span[0], flags)
		}

		if kept := slices.IndexFunc(flags[1:], func(flag string) bool { return strings.HasPrefix(flag, "K") }); kept >= 0 {
			t.Fatalf("the part from %v holds a second keyframe", span[0])
		}

		total += len(flags)
	}

	if total != 12*24 {
		t.Fatalf("the parts hold %d frames together", total)
	}
}

func TestKeyframesFoundThroughTheIndexMatchAScanOfTheWholeFile(t *testing.T) {
	held, folder := cutLink(t)

	run, path, done, err := held.cutSource(folder, "movie.mkv")
	if err != nil {
		t.Fatal(err)
	}
	defer done()

	found, err := sought(context.Background(), run, path, 0, 20)
	if err != nil {
		t.Fatal(err)
	}

	whole, err := scanned(context.Background(), run, path)
	if err != nil {
		t.Fatal(err)
	}

	if !slices.Equal(found, whole) {
		t.Fatalf("the index gave %v and the whole file %v", found, whole)
	}
}

func TestKeyframesAreMeasuredFromWhereTheVideoStarts(t *testing.T) {
	if sparse([]float64{600, 650, 700}, 600, 150) {
		t.Fatal("a video that starts at ten minutes has no gap before its first keyframe")
	}
}

func TestKeyframesTooFarApartAreSparse(t *testing.T) {
	if sparse([]float64{0, 30, 60, 90}, 0, 120) {
		t.Fatal("keyframes every 30 seconds are close enough")
	}

	if !sparse([]float64{0, 30}, 0, 120) || !sparse([]float64{}, 0, 120) {
		t.Fatal("a gap longer than one cut is sparse")
	}
}

func TestACutNamesAShortSpanAndHowToCarryTheSound(t *testing.T) {
	for _, wanted := range []Cutting{
		{From: 8, To: 8, Audio: "copy"},
		{From: 16, To: 8, Audio: "copy"},
		{From: -1, To: 8, Audio: "copy"},
		{From: 0, To: MostCut + 1, Audio: "copy"},
	} {
		if _, err := cutArgs(wanted, "movie.mkv"); !errors.Is(err, ErrCutSpan) {
			t.Fatalf("%v cut with %v", wanted, err)
		}
	}

	if _, err := cutArgs(Cutting{From: 0, To: 6, Audio: "flac"}, "movie.mkv"); !errors.Is(err, ErrCutAudio) {
		t.Fatalf("a flac cut answered %v", err)
	}

	for _, track := range []int{-1, MostTracks} {
		if _, err := cutArgs(Cutting{From: 0, To: 6, Audio: "copy", Track: track}, "movie.mkv"); !errors.Is(err, ErrCutTrack) {
			t.Fatalf("track %d answered %v", track, err)
		}
	}

	if _, err := cutArgs(Cutting{From: 0, To: 6, Audio: "copy", Video: "vp9"}, "movie.mkv"); !errors.Is(err, ErrCutVideo) {
		t.Fatalf("a vp9 cut answered %v", err)
	}

	for _, wanted := range []Cutting{
		{From: 0, To: 6, Audio: "copy", Height: 480},
		{From: 0, To: 6, Audio: "copy", Video: "h264", Height: 481},
		{From: 0, To: 6, Audio: "copy", Video: "h264", Height: 1080},
	} {
		if _, err := cutArgs(wanted, "movie.mkv"); !errors.Is(err, ErrCutSize) {
			t.Fatalf("%v cut with %v", wanted, err)
		}
	}

	args, err := cutArgs(Cutting{From: 0, To: 6, Audio: "copy", Track: 2}, "movie.mkv")
	if err != nil || !slices.Contains(args, "0:a:2?") {
		t.Fatalf("track 2 is cut with %v, %v", args, err)
	}
}

func TestTheSoundTrackMarkedDefaultIsChosenAndTheFirstOtherwise(t *testing.T) {
	stream := func(kind, name string, marked int) string {
		return fmt.Sprintf(`{"codec_type":%q,"codec_name":%q,"pix_fmt":"yuv420p","disposition":{"default":%d}}`, kind, name, marked)
	}
	said := func(streams ...string) []byte {
		return []byte(`{"format":{"start_time":"0.5","duration":"20"},"streams":[` + strings.Join(streams, ",") + `]}`)
	}

	found, err := probedStreams(said(stream("video", "h264", 1), stream("audio", "dts", 0), stream("audio", "ac3", 1), stream("audio", "aac", 1)))
	if err != nil || found.Audio != "ac3" || found.Track != 1 || found.Start != 0.5 || found.Pixels != "yuv420p" {
		t.Fatalf("found %+v, %v", found, err)
	}

	found, err = probedStreams(said(stream("video", "h264", 1), stream("audio", "dts", 0), stream("audio", "ac3", 0)))
	if err != nil || found.Audio != "dts" || found.Track != 0 {
		t.Fatalf("found %+v, %v", found, err)
	}
}

func TestCoverArtIsNotTheVideosPicture(t *testing.T) {
	said := []byte(`{"format":{"start_time":"0","duration":"20"},"streams":[` +
		`{"codec_type":"video","codec_name":"mjpeg","pix_fmt":"yuvj420p","disposition":{"default":0,"attached_pic":1}},` +
		`{"codec_type":"video","codec_name":"png","pix_fmt":"rgb24","disposition":{"default":0,"timed_thumbnails":1}},` +
		`{"codec_type":"video","codec_name":"hevc","pix_fmt":"yuv420p","disposition":{"default":0,"still_image":1}},` +
		`{"codec_type":"video","codec_name":"h264","pix_fmt":"yuv420p","disposition":{"default":1,"attached_pic":0}}]}`)

	found, err := probedStreams(said)
	if err != nil || found.Video != "h264" || found.Pixels != "yuv420p" {
		t.Fatalf("found %+v, %v", found, err)
	}

	args, err := cutArgs(Cutting{From: 0, To: 6, Audio: "copy"}, "movie.mkv")
	if err != nil || !slices.Contains(args, "0:V:0") {
		t.Fatalf("the picture is cut with %v, %v", args, err)
	}
}

func TestAMachineConvertsOnlyWithTheH264Encoder(t *testing.T) {
	for said, converts := range map[string]bool{
		" V....D libx264              libx264 H.264\n":     true,
		" V....D libx264rgb           libx264 H.264 RGB\n": false,
		" A....D libx264              not a picture\n":     false,
		"": false,
	} {
		if got := encodes(said); got != converts {
			t.Fatalf("%q converts %v", said, got)
		}
	}
}

func TestAMachineWithTheEncoderSaysItConverts(t *testing.T) {
	held, _ := cutLink(t)

	listed, err := exec.Command("ffmpeg", "-v", "error", "-hide_banner", "-encoders").Output()
	if err != nil {
		t.Skip("ffmpeg could not list its encoders")
	}

	run := held.Runner
	if confine, err := extract.Sandbox(); err == nil {
		run = extract.Limited{Confine: confine}
	}

	if got := Converts(context.Background(), run, held.Work); got != encodes(string(listed)) {
		t.Fatalf("the machine converts %v", got)
	}

	if entries, err := os.ReadDir(held.Work); err != nil || len(entries) != 0 {
		t.Fatalf("the check left %v behind, %v", entries, err)
	}
}

func TestOnlyKeyframesAreListedOnceInOrder(t *testing.T) {
	listed := "4.000000,4.000000,K__\n0.083000,0.083000,___\n0.000000,0.000000,K__\nN/A,N/A,K__\n4.000000,3.900000,K__\n8.000000,8.000000,K_D\nN/A,12.000000,K__,\n"

	if got := keyframeTimes(listed); !slices.Equal(got, []float64{0, 4, 8, 12}) {
		t.Fatalf("the keyframes are %v", got)
	}
}

func TestACutOutsideTheSharedFoldersIsRefused(t *testing.T) {
	held, folder := cutLink(t)

	err := held.cutTo(context.Background(), Cutting{Folder: folder, Path: "../movie.mkv", From: 0, To: 4, Audio: "copy"}, &bytes.Buffer{})
	if err == nil {
		t.Fatal("a cut outside the folder ran")
	}

	held.Lend = false

	if err := held.cutTo(context.Background(), Cutting{Folder: folder, Path: "movie.mkv", From: 0, To: 4, Audio: "copy"}, &bytes.Buffer{}); !errors.Is(err, ErrNotLent) {
		t.Fatalf("a machine that lends nothing cut with %v", err)
	}
}

func TestAPictureAPhoneCannotPlayIsConvertedToH264WithEveryFrameOnce(t *testing.T) {
	held, folder := cutLink(t)

	made := exec.Command("ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=321x241:rate=24",
		"-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000", "-t", "12",
		"-c:v", "mpeg4", "-vtag", "XVID", "-bf", "2", "-g", "96", "-c:a", "ac3", filepath.Join(folder, "old.avi"))
	if said, err := made.CombinedOutput(); err != nil {
		t.Skipf("ffmpeg could not make a test movie: %v\n%s", err, said)
	}

	found, err := held.keyframed(context.Background(), Read{Folder: folder, Path: "old.avi"})
	if err != nil {
		t.Fatal(err)
	}

	if found.Video != "mpeg4" || len(found.Keyframes) < 3 {
		t.Fatalf("the picture is %q with keyframes %v", found.Video, found.Keyframes)
	}

	first, second := found.Keyframes[1]-0.0005, found.Keyframes[2]-0.0005
	shown := []float64{}

	for _, span := range [][2]float64{{0, 1.7}, {1.7, first}, {first, first + 2.3}, {first + 2.3, second}, {second, 12.1}} {
		out := &bytes.Buffer{}
		if err := held.cutTo(context.Background(), Cutting{Folder: folder, Path: "old.avi", From: span[0], To: span[1], Audio: "copy", Video: "h264"}, out); err != nil {
			t.Fatal(err)
		}

		segment := filepath.Join(t.TempDir(), "segment.ts")
		if err := os.WriteFile(segment, out.Bytes(), 0o600); err != nil {
			t.Fatal(err)
		}

		said, err := exec.Command("ffprobe", "-v", "error", "-select_streams", "v:0",
			"-show_entries", "stream=codec_name,pix_fmt,width,height:packet=flags", "-of", "csv=p=0", segment).Output()
		if err != nil {
			t.Fatal(err)
		}

		if lines := strings.Split(strings.TrimSpace(string(said)), "\n"); !strings.HasPrefix(lines[0], "K") || !strings.HasPrefix(lines[len(lines)-1], "h264,320,240,yuv420p") {
			t.Fatalf("the part from %v opens with %q and is %q", span[0], lines[0], lines[len(lines)-1])
		}

		picture := packetTimes(t, segment, "v:0")
		if len(picture) == 0 {
			t.Fatalf("the part from %v holds no picture", span[0])
		}

		sound := packetTimes(t, segment, "a:0")
		if len(sound) == 0 || sound[0] < picture[0]-0.1 || sound[len(sound)-1] > picture[len(picture)-1]+0.1 {
			t.Fatalf("the part from %v holds sound from %v", span[0], sound[:1])
		}

		shown = append(shown, picture...)
	}

	if len(shown) != 12*24 {
		t.Fatalf("the parts hold %d frames", len(shown))
	}

	for index := 1; index < len(shown); index++ {
		if gap := shown[index] - shown[index-1]; gap < 0.04 || gap > 0.043 {
			t.Fatalf("frame %d follows the one before by %v seconds", index, gap)
		}
	}
}

func TestAMovieSaysHowLargeItsPictureIsAndHowFastItRuns(t *testing.T) {
	held, folder := cutLink(t)

	found, err := held.keyframed(context.Background(), Read{Folder: folder, Path: "movie.mkv"})
	if err != nil {
		t.Fatal(err)
	}

	if found.Width != 320 || found.Height != 240 || found.Rate <= 0 {
		t.Fatalf("the picture is %dx%d at %d bits a second", found.Width, found.Height, found.Rate)
	}
}

func TestASmallerSizeIsCutAtThatHeightOverTheSameSpan(t *testing.T) {
	held, folder := cutLink(t)

	made := exec.Command("ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=1280x720:rate=24",
		"-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000", "-t", "12",
		"-c:v", "libx264", "-preset", "ultrafast", "-g", "96", "-keyint_min", "96", "-sc_threshold", "0", "-c:a", "ac3", filepath.Join(folder, "wide.mkv"))
	if said, err := made.CombinedOutput(); err != nil {
		t.Skipf("ffmpeg could not make a test movie: %v\n%s", err, said)
	}

	out := &bytes.Buffer{}
	if err := held.cutTo(context.Background(), Cutting{Folder: folder, Path: "wide.mkv", From: 3.9995, To: 7.9995, Audio: "aac", Video: "h264", Height: 360}, out); err != nil {
		t.Fatal(err)
	}

	segment := filepath.Join(t.TempDir(), "segment.ts")
	if err := os.WriteFile(segment, out.Bytes(), 0o600); err != nil {
		t.Fatal(err)
	}

	said, err := exec.Command("ffprobe", "-v", "error", "-select_streams", "v:0",
		"-show_entries", "stream=codec_name,width,height", "-of", "csv=p=0", segment).Output()
	if err != nil {
		t.Fatal(err)
	}

	if !strings.HasPrefix(string(said), "h264,640,360") {
		t.Fatalf("the smaller part is %q", said)
	}

	whole := &bytes.Buffer{}
	if err := held.cutTo(context.Background(), Cutting{Folder: folder, Path: "wide.mkv", From: 3.9995, To: 7.9995, Audio: "copy"}, whole); err != nil {
		t.Fatal(err)
	}

	copied := filepath.Join(t.TempDir(), "copied.ts")
	if err := os.WriteFile(copied, whole.Bytes(), 0o600); err != nil {
		t.Fatal(err)
	}

	picture, original := packetTimes(t, segment, "v:0"), packetTimes(t, copied, "v:0")
	if len(picture) != len(original) || len(picture) != 4*24 {
		t.Fatalf("the smaller part holds %d frames and the copied one %d", len(picture), len(original))
	}

	if apart := picture[0] - original[0]; apart < -0.001 || apart > 0.001 {
		t.Fatalf("the smaller part starts %v seconds from the copied one", apart)
	}
}
