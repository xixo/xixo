package link

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"mime/multipart"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"
)

const mostUploadAnswer = 64 << 10

type Uploading struct {
	Xixo   string
	Token  string
	File   string
	Path   string
	Into   string
	Client *http.Client
	Out    io.Writer
}

type Uploaded struct {
	FeedID    string `json:"feed_id"`
	Path      string `json:"path"`
	Mime      string `json:"mime"`
	Duplicate bool   `json:"duplicate"`
	Twin      string `json:"twin"`
}

func Upload(ctx context.Context, u Uploading) (*Uploaded, error) {
	file, err := os.Open(u.File)
	if err != nil {
		return nil, err
	}
	defer file.Close()

	info, err := file.Stat()
	if err != nil {
		return nil, err
	}

	if info.IsDir() {
		return nil, fmt.Errorf("%s is a folder; upload takes one file", u.File)
	}

	path := u.Path
	if path == "" {
		path = filepath.Base(u.File)
	}

	reader, writer := io.Pipe()
	form := multipart.NewWriter(writer)
	counted := &counting{reader: file, total: info.Size(), out: u.Out, started: time.Now()}

	go func() {
		writer.CloseWithError(formed(form, path, u.Into, counted))
	}()

	request, err := http.NewRequestWithContext(ctx, http.MethodPost, u.Xixo+"/uploads", reader)
	if err != nil {
		return nil, err
	}

	request.Header.Set("Content-Type", form.FormDataContentType())
	request.Header.Set("Accept", "application/json")
	request.Header.Set("Authorization", "Bearer "+u.Token)

	response, err := u.client().Do(request)
	if err != nil {
		return nil, unreachable(err, u.Xixo)
	}
	defer response.Body.Close()

	counted.done()

	raw, _ := io.ReadAll(io.LimitReader(response.Body, mostUploadAnswer))

	switch response.StatusCode {
	case http.StatusAccepted, http.StatusOK:
	case http.StatusUnauthorized, http.StatusForbidden:
		return nil, errors.New("xixo did not take your sign-in. Run xixo-link login again")
	default:
		return nil, failed("xixo did not take the file", response, raw)
	}

	held := &Uploaded{}
	if err := json.Unmarshal(raw, held); err != nil || (held.FeedID == "" && !held.Duplicate) {
		return nil, errAnswer
	}

	return held, nil
}

func formed(form *multipart.Writer, path, into string, body io.Reader) error {
	if err := form.WriteField("path", path); err != nil {
		return err
	}

	if into != "" {
		if err := form.WriteField("resource", into); err != nil {
			return err
		}
	}

	part, err := form.CreateFormFile("file", filepath.Base(path))
	if err != nil {
		return err
	}

	if _, err := io.Copy(part, body); err != nil {
		return err
	}

	return form.Close()
}

func (u Uploading) client() *http.Client {
	if u.Client != nil {
		return u.Client
	}

	return &http.Client{}
}

type counting struct {
	reader  io.Reader
	total   int64
	sent    int64
	shown   int64
	out     io.Writer
	started time.Time
}

func (c *counting) Read(p []byte) (int, error) {
	n, err := c.reader.Read(p)
	c.sent += int64(n)

	if c.out != nil && c.total >= 8<<20 && c.sent-c.shown >= c.total/20 {
		c.shown = c.sent
		fmt.Fprintf(c.out, "\r  %3d%% of %s sent", c.sent*100/c.total, Bytes(c.total))
	}

	return n, err
}

func (c *counting) done() {
	if c.out != nil && c.shown > 0 {
		fmt.Fprintf(c.out, "\r  %s sent in %s\n", Bytes(c.sent), time.Since(c.started).Round(time.Second))
	}
}

func Bytes(n int64) string {
	units := []string{"bytes", "KB", "MB", "GB", "TB"}
	value := float64(n)
	unit := 0

	for value >= 1024 && unit < len(units)-1 {
		value /= 1024
		unit++
	}

	if unit == 0 {
		return fmt.Sprintf("%d bytes", n)
	}

	return strings.TrimSuffix(strings.TrimSuffix(fmt.Sprintf("%.1f", value), "0"), ".") + " " + units[unit]
}
