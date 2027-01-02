package link

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math"
	"os"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/xixo/xixo/link/internal/extract"
)

const (
	verbKeyframes = "keyframes"
	verbCut       = "cut"

	MostKeyframes = 50000
	MostCut       = 60.0
	MostTracks    = 64
	KeyframesIn   = 80 * time.Second
	EncodersIn    = 20 * time.Second
	encoder       = "libx264"
	CutIn         = 2 * time.Minute
	cutReadPast   = 5.0
	convertPast   = 1.0
	convertHeight = 1080
	keyframeStep  = 2.0
	mostSought    = 4000
)

var (
	ErrCutSpan  = fmt.Errorf("a cut names a start before its end, at most %v seconds apart", MostCut)
	ErrCutAudio = errors.New("a cut copies its sound or converts it to aac")
	ErrCutVideo = errors.New("a cut copies its picture or converts it to h264")
	ErrCutSize  = errors.New("a cut names a height of 360, 480, or 720 only for a picture it converts to h264")
	ErrCutTrack = fmt.Errorf("a cut names one of a video's first %d sound tracks", MostTracks)
	ErrNoCuts   = errors.New("xixo link needs ffmpeg and ffprobe on this machine to cut video")
)

type Keyframes struct {
	Start     float64   `json:"start"`
	Duration  float64   `json:"duration"`
	Video     string    `json:"video"`
	Audio     string    `json:"audio"`
	Track     int       `json:"track"`
	Pixels    string    `json:"pixels"`
	Width     int       `json:"width"`
	Height    int       `json:"height"`
	Rate      int64     `json:"rate"`
	Keyframes []float64 `json:"keyframes"`
}

type Cutting struct {
	Folder string  `json:"folder"`
	Path   string  `json:"path"`
	From   float64 `json:"from"`
	To     float64 `json:"to"`
	Audio  string  `json:"audio"`
	Video  string  `json:"video"`
	Track  int     `json:"track"`
	Height int     `json:"height,omitempty"`
}

var cutSizes = map[int]string{360: "700k", 480: "1400k", 720: "2800k"}

func Cuts(run extract.Runner) bool {
	return extract.CanRun(run, "ffmpeg", "ffprobe")
}

func Converts(ctx context.Context, run extract.Runner, within string) bool {
	if !Cuts(run) {
		return false
	}

	work, err := os.MkdirTemp(within, "encoders-*")
	if err != nil {
		return false
	}
	defer os.RemoveAll(work)

	said, err := extract.Within(run, work, MostWork).Run(ctx, EncodersIn, "ffmpeg", "-v", "error", "-hide_banner", "-encoders")
	if err != nil {
		return false
	}

	return encodes(string(said))
}

func encodes(listed string) bool {
	for line := range strings.Lines(listed) {
		if fields := strings.Fields(line); len(fields) > 1 && strings.HasPrefix(fields[0], "V") && fields[1] == encoder {
			return true
		}
	}

	return false
}

func (a *Link) keyframes(ctx context.Context, asked *Request) {
	wanted := Read{}
	if err := strictly(asked.Args, &wanted); err != nil {
		a.refuse(ctx, asked.Request, err)

		return
	}

	found, err := a.keyframed(ctx, wanted)
	if err != nil {
		a.refuse(ctx, asked.Request, err)

		return
	}

	a.reply(ctx, asked.Request, found)
}

func (a *Link) keyframed(ctx context.Context, wanted Read) (Keyframes, error) {
	run, path, done, err := a.cutSource(wanted.Folder, wanted.Path)
	if err != nil {
		return Keyframes{}, err
	}
	defer done()

	said, err := run.Run(ctx, KeyframesIn, "ffprobe", "-v", "error",
		"-show_entries", "format=start_time,duration,bit_rate:stream=codec_type,codec_name,pix_fmt,width,height:stream_disposition=default,attached_pic,timed_thumbnails,still_image", "-of", "json", path)
	if err != nil {
		return Keyframes{}, fmt.Errorf("ffprobe could not read the video: %w", err)
	}

	found, err := probedStreams(said)
	if err != nil {
		return Keyframes{}, err
	}

	found.Keyframes, err = sought(ctx, run, path, found.Start, found.Duration)
	if err != nil {
		return Keyframes{}, err
	}

	if sparse(found.Keyframes, found.Start, found.Duration) {
		found.Keyframes, err = scanned(ctx, run, path)
		if err != nil {
			return Keyframes{}, err
		}
	}

	return found, nil
}

func sought(ctx context.Context, run extract.Runner, path string, start, duration float64) ([]float64, error) {
	if duration <= 0 || math.IsNaN(duration) || math.IsInf(duration, 0) {
		return []float64{}, nil
	}

	step := math.Max(keyframeStep, duration/mostSought)
	intervals := []string{}

	for at := 0.0; at < duration; at += step {
		intervals = append(intervals, seconds(start+at)+"%+#1")
	}

	return listed(ctx, run, path, "-read_intervals", strings.Join(intervals, ","))
}

func scanned(ctx context.Context, run extract.Runner, path string) ([]float64, error) {
	return listed(ctx, run, path)
}

func listed(ctx context.Context, run extract.Runner, path string, only ...string) ([]float64, error) {
	args := append([]string{"-v", "error", "-select_streams", "V:0"}, only...)
	args = append(args, "-show_entries", "packet=pts_time,dts_time,flags", "-of", "csv=p=0", path)

	said, err := run.Run(ctx, KeyframesIn, "ffprobe", args...)
	if err != nil {
		return nil, fmt.Errorf("ffprobe could not list the video's keyframes: %w", err)
	}

	return keyframeTimes(string(said)), nil
}

func sparse(times []float64, start, duration float64) bool {
	last := start

	for _, at := range append(slices.Clone(times), start+duration) {
		if at-last > MostCut {
			return true
		}

		last = at
	}

	return false
}

func probedStreams(said []byte) (Keyframes, error) {
	held := struct {
		Format struct {
			Start    string `json:"start_time"`
			Duration string `json:"duration"`
			Rate     string `json:"bit_rate"`
		} `json:"format"`
		Streams []struct {
			Type   string `json:"codec_type"`
			Name   string `json:"codec_name"`
			Pixels string `json:"pix_fmt"`
			Width  int    `json:"width"`
			Height int    `json:"height"`
			Marked struct {
				Default    int `json:"default"`
				Attached   int `json:"attached_pic"`
				Thumbnails int `json:"timed_thumbnails"`
				Still      int `json:"still_image"`
			} `json:"disposition"`
		} `json:"streams"`
	}{}

	if err := json.Unmarshal(said, &held); err != nil {
		return Keyframes{}, fmt.Errorf("ffprobe answered with something other than json: %w", err)
	}

	found := Keyframes{Keyframes: []float64{}}
	found.Duration, _ = strconv.ParseFloat(held.Format.Duration, 64)
	found.Start, _ = strconv.ParseFloat(held.Format.Start, 64)
	found.Rate, _ = strconv.ParseInt(held.Format.Rate, 10, 64)

	if math.IsNaN(found.Start) || math.IsInf(found.Start, 0) || found.Start < 0 {
		found.Start = 0
	}

	sounds, chosen := 0, false

	for _, stream := range held.Streams {
		switch {
		case stream.Type == "video" && stream.Marked.Attached+stream.Marked.Thumbnails+stream.Marked.Still > 0:
		case stream.Type == "video" && found.Video == "":
			found.Video = stream.Name
			found.Pixels = stream.Pixels
			found.Width, found.Height = stream.Width, stream.Height
		case stream.Type == "audio":
			if sounds < MostTracks && !chosen && (found.Audio == "" || stream.Marked.Default == 1) {
				found.Audio, found.Track = stream.Name, sounds
				chosen = stream.Marked.Default == 1
			}

			sounds++
		}
	}

	return found, nil
}

func keyframeTimes(listed string) []float64 {
	times := []float64{}

	for line := range strings.Lines(listed) {
		fields := strings.Split(strings.TrimSpace(line), ",")
		if len(fields) < 3 || !strings.HasPrefix(fields[2], "K") {
			continue
		}

		seconds, err := strconv.ParseFloat(fields[0], 64)
		if err != nil {
			seconds, err = strconv.ParseFloat(fields[1], 64)
		}

		if err != nil || math.IsNaN(seconds) || math.IsInf(seconds, 0) || seconds < 0 {
			continue
		}

		times = append(times, seconds)
	}

	slices.Sort(times)
	times = slices.Compact(times)

	if len(times) > MostKeyframes {
		times = times[:MostKeyframes]
	}

	return times
}

func (a *Link) cut(ctx context.Context, asked *Request) {
	wanted := Cutting{}
	if err := strictly(asked.Args, &wanted); err != nil {
		a.refuse(ctx, asked.Request, err)

		return
	}

	a.sent(ctx, asked.Request, func(out io.Writer) error { return a.cutTo(ctx, wanted, out) })
}

func (a *Link) cutTo(ctx context.Context, wanted Cutting, out io.Writer) error {
	run, path, done, err := a.cutSource(wanted.Folder, wanted.Path)
	if err != nil {
		return err
	}
	defer done()

	args, err := cutArgs(wanted, path)
	if err != nil {
		return err
	}

	if err := run.RunTo(ctx, CutIn, out, "ffmpeg", args...); err != nil {
		return fmt.Errorf("ffmpeg could not cut the video: %w", err)
	}

	return nil
}

func cutArgs(wanted Cutting, path string) ([]string, error) {
	span := wanted.To - wanted.From
	if math.IsNaN(span) || wanted.From < 0 || span <= 0 || span > MostCut {
		return nil, ErrCutSpan
	}

	if wanted.Track < 0 || wanted.Track >= MostTracks {
		return nil, ErrCutTrack
	}

	sound := []string{"-c:a", "copy"}

	switch wanted.Audio {
	case "copy":
	case "aac":
		sound = []string{"-c:a", "aac", "-ac", "2", "-b:a", "192k"}
	default:
		return nil, ErrCutAudio
	}

	from, to := seconds(wanted.From), seconds(wanted.To)
	within := fmt.Sprintf("noise=drop=lt(pts*tb\\,%s)+gte(pts*tb\\,%s)", from, to)
	pictures := fmt.Sprintf("noise=drop=st(0\\,if(key*gte(pts*tb\\,%s)\\,2\\,if(key*gte(pts*tb\\,%s)*eq(ld(0)\\,0)\\,1\\,ld(0))))*0+not(eq(ld(0)\\,1))", to, from)
	picture, past := []string{"-c:v", "copy"}, cutReadPast

	rate, sized := cutSizes[wanted.Height]
	if wanted.Height != 0 && (!sized || wanted.Video != "h264") {
		return nil, ErrCutSize
	}

	switch wanted.Video {
	case "", "copy":
	case "h264":
		height := convertHeight
		if sized {
			height = wanted.Height
		}

		pictures, past = "null", convertPast
		picture = []string{"-c:v", encoder, "-preset", "veryfast", "-crf", "21", "-bf", "0", "-pix_fmt", "yuv420p",
			"-vf", fmt.Sprintf("trim=start=%s:end=%s,scale=-2:min(%d\\,trunc(ih/2)*2)", from, to, height)}

		if sized {
			picture = append(picture, "-maxrate", rate, "-bufsize", rate)
		}
	default:
		return nil, ErrCutVideo
	}

	args := []string{"-v", "error", "-nostdin", "-copyts"}
	if wanted.From > 0 {
		args = append(args, "-ss", from)
	}

	args = append(args, "-i", path, "-to", seconds(wanted.To+past),
		"-map", "0:V:0", "-map", "0:a:"+strconv.Itoa(wanted.Track)+"?")
	args = append(args, picture...)
	args = append(args, sound...)

	return append(args, "-bsf:v", pictures, "-bsf:a", within, "-sn", "-dn", "-f", "mpegts", "pipe:1"), nil
}

func seconds(value float64) string {
	return strconv.FormatFloat(value, 'f', 6, 64)
}

func (a *Link) cutSource(folder, path string) (extract.Runner, string, func(), error) {
	if err := a.lent(); err != nil {
		return nil, "", nil, err
	}

	if !Cuts(a.Runner) {
		return nil, "", nil, ErrNoCuts
	}

	opened, err := a.Folders.Open(folder, path)
	if err != nil {
		return nil, "", nil, err
	}

	work, err := os.MkdirTemp(a.Work, "cut-*")
	if err != nil {
		opened.Close()

		return nil, "", nil, err
	}

	done := func() {
		opened.Forget()
		opened.Close()
		os.RemoveAll(work)
	}

	from, err := extract.InPlace(opened.File(), work, safeExtension(path))
	if err != nil {
		done()

		return nil, "", nil, err
	}

	return extract.Reading(extract.Within(a.Runner, work, MostWork), from), from.Path, done, nil
}
