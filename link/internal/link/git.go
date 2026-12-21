package link

import (
	"context"
	"encoding/base64"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/xixo/xixo/link/internal/extract"
	"github.com/xixo/xixo/link/internal/folders"
)

const (
	verbGit       = "git"
	MostGitPush   = 1 << 30
	MostGitOutput = 4 << 30
	GitServedIn   = 30 * time.Minute
	GitRunIn      = 2 * time.Minute
	gitMostArgs   = 400
	gitMostArg    = 4096
)

var (
	ErrNoGit           = errors.New("xixo link has no git it can run on this machine")
	ErrGitRepository   = errors.New("xixo names a repository by its number")
	ErrGitAsked        = errors.New("xixo link runs only the git commands a repository xixo hosts needs")
	ErrGitServed       = errors.New("xixo link serves a repository only to git's smart HTTP: its refs, fetches, and pushes")
	ErrGitTooLarge     = fmt.Errorf("a push to a repository on this machine is at most %d bytes", MostGitPush)
	ErrGitOutput       = fmt.Errorf("git sent more than %d bytes", MostGitOutput)
	ErrGitSharedWithin = errors.New("a writable shared folder holds xixo link's repositories, so xixo link runs no git")

	repositoryNumber = regexp.MustCompile(`^[1-9][0-9]{0,17}$`)
	gitProtocol      = regexp.MustCompile(`^version=[0-2]$`)
	gitUser          = regexp.MustCompile(`^[A-Za-z0-9._@:-]{0,200}$`)
	gitContentType   = regexp.MustCompile(`^[a-z0-9./+-]{0,100}$`)
)

var gitServedPaths = map[string]string{
	"info/refs":        "GET",
	"git-upload-pack":  "POST",
	"git-receive-pack": "POST",
}

var gitServices = []string{"git-upload-pack", "git-receive-pack"}

var gitFlags = map[string][]string{
	"rev-parse":    {"--verify", "--quiet"},
	"symbolic-ref": {"--quiet", "--short"},
	"for-each-ref": {"--format="},
	"update-ref":   {},
	"ls-tree":      {"-r", "-l"},
	"diff":         {"--name-status", "--no-renames", "-z"},
	"cat-file":     {"-e"},
}

var gitConfigured = [][2]string{
	{"core.hooksPath", os.DevNull},
	{"core.fsmonitor", "false"},
	{"receive.fsckObjects", "true"},
	{"receive.maxInputSize", strconv.Itoa(MostGitPush)},
	{"transfer.hideRefs", "refs/xixo"},
	{"http.uploadpack", "true"},
	{"http.receivepack", "true"},
	{"gc.autoDetach", "false"},
	{"init.defaultBranch", "main"},
}

type Gitting struct {
	Repository  string   `json:"repository"`
	Do          string   `json:"do"`
	Args        []string `json:"args,omitempty"`
	Method      string   `json:"method,omitempty"`
	Path        string   `json:"path,omitempty"`
	Service     string   `json:"service,omitempty"`
	ContentType string   `json:"content_type,omitempty"`
	Encoding    string   `json:"encoding,omitempty"`
	Protocol    string   `json:"protocol,omitempty"`
	User        string   `json:"user,omitempty"`
	Upload      string   `json:"upload,omitempty"`
	Size        int64    `json:"size,omitempty"`
}

func (a *Link) gitReady() error {
	if a.Git == nil || !filepath.IsAbs(a.GitProgram) || a.Repositories == "" || !filepath.IsAbs(a.Repositories) {
		return ErrNoGit
	}

	for _, folder := range a.Folders.Writable() {
		if folders.Within(a.Repositories, folder) {
			return ErrGitSharedWithin
		}
	}

	return nil
}

func (a *Link) GitWorks(ctx context.Context) error {
	if err := a.gitReady(); err != nil {
		return err
	}

	run := a.gitRunner(gitEnvironment(a.Repositories), nil)
	_, err := run.Run(ctx, 30*time.Second, a.GitProgram, "--version")

	return err
}

func (a *Link) git(ctx context.Context, asked *Request) {
	wanted := Gitting{}
	if err := strictly(asked.Args, &wanted); err != nil {
		a.refuse(ctx, asked.Request, err)

		return
	}

	if wanted.Do == "delete" {
		if err := a.gitDelete(wanted); err != nil {
			a.refuse(ctx, asked.Request, err)

			return
		}

		a.reply(ctx, asked.Request, Size{})

		return
	}

	a.sent(ctx, asked.Request, func(out io.Writer) error { return a.gitted(ctx, wanted, out) })
}

func (a *Link) sent(ctx context.Context, request string, write func(io.Writer) error) {
	out := &chunked{ctx: ctx, link: a, request: request, held: make([]byte, 0, a.Chunk)}

	if err := write(out); err != nil {
		a.refuse(ctx, request, err)

		return
	}

	if err := out.flush(); err != nil {
		return
	}

	a.reply(ctx, request, Size{Size: out.sent})
}

func (a *Link) gitted(ctx context.Context, wanted Gitting, out io.Writer) error {
	if err := a.gitReady(); err != nil {
		return err
	}

	dir, err := a.repository(wanted.Repository)
	if err != nil {
		return err
	}

	if err := a.prepared(ctx, dir); err != nil {
		return err
	}

	switch wanted.Do {
	case "init":
		return nil
	case "run":
		args, err := gitAllowed(wanted.Args)
		if err != nil {
			return err
		}

		run := a.gitRunner(append(gitEnvironment(a.Repositories), "GIT_DIR="+dir), nil)

		return gitCapped(run.RunTo(ctx, GitRunIn, &limited{to: out, most: MostGitOutput}, a.GitProgram, args...))
	case "serve":
		return a.gitServe(ctx, wanted, out)
	default:
		return ErrGitAsked
	}
}

func (a *Link) gitServe(ctx context.Context, wanted Gitting, out io.Writer) error {
	env, err := gitCGI(a.Repositories, wanted)
	if err != nil {
		return err
	}

	var body io.Reader

	if wanted.Method == "POST" {
		if wanted.Size < 0 || wanted.Size > MostGitPush+(1<<20) {
			return ErrGitTooLarge
		}

		uploaded, err := gitUploaded(ctx, a, wanted.Upload, wanted.Size)
		if err != nil {
			return err
		}
		defer uploaded.Close()

		body = io.LimitReader(uploaded, wanted.Size)
	}

	run := a.gitRunner(env, body)

	return gitCapped(run.RunTo(ctx, GitServedIn, &limited{to: out, most: MostGitOutput}, a.GitProgram, "http-backend"))
}

var gitUploaded = func(ctx context.Context, a *Link, upload string, size int64) (io.ReadCloser, error) {
	response, err := a.upload(ctx, upload, size)
	if err != nil {
		return nil, err
	}

	return response.Body, nil
}

func gitCGI(root string, wanted Gitting) ([]string, error) {
	method, known := gitServedPaths[wanted.Path]
	if !known || wanted.Method != method {
		return nil, ErrGitServed
	}

	query := ""
	if wanted.Path == "info/refs" {
		if !slices.Contains(gitServices, wanted.Service) {
			return nil, ErrGitServed
		}

		query = "service=" + wanted.Service
	}

	if !gitContentType.MatchString(wanted.ContentType) || (wanted.Encoding != "" && wanted.Encoding != "gzip") {
		return nil, ErrGitServed
	}

	if (wanted.Protocol != "" && !gitProtocol.MatchString(wanted.Protocol)) || !gitUser.MatchString(wanted.User) {
		return nil, ErrGitServed
	}

	env := append(gitEnvironment(root),
		"GIT_PROJECT_ROOT="+root,
		"GIT_HTTP_EXPORT_ALL=1",
		"PATH_INFO=/"+wanted.Repository+".git/"+wanted.Path,
		"REQUEST_METHOD="+wanted.Method,
		"QUERY_STRING="+query,
		"CONTENT_TYPE="+wanted.ContentType,
		"REMOTE_USER="+wanted.User,
		"REMOTE_ADDR=127.0.0.1",
	)

	if wanted.Method == "POST" {
		env = append(env, "CONTENT_LENGTH="+strconv.FormatInt(wanted.Size, 10))
	}

	if wanted.Encoding != "" {
		env = append(env, "HTTP_CONTENT_ENCODING="+wanted.Encoding)
	}

	if wanted.Protocol != "" {
		env = append(env, "GIT_PROTOCOL="+wanted.Protocol)
	}

	return env, nil
}

func gitAllowed(args []string) ([]string, error) {
	if len(args) == 0 || len(args) > gitMostArgs {
		return nil, ErrGitAsked
	}

	allowed, known := gitFlags[args[0]]
	if !known {
		return nil, ErrGitAsked
	}

	ended := false

	for _, arg := range args[1:] {
		if len(arg) > gitMostArg || strings.ContainsRune(arg, 0) {
			return nil, ErrGitAsked
		}

		if ended || !strings.HasPrefix(arg, "-") {
			continue
		}

		if arg == "--" {
			ended = true

			continue
		}

		if !gitFlagAllowed(allowed, arg) {
			return nil, ErrGitAsked
		}
	}

	held := []string{args[0]}
	if args[0] == "diff" {
		held = append(held, "--no-ext-diff", "--no-textconv")
	}

	return append(held, args[1:]...), nil
}

func gitFlagAllowed(allowed []string, arg string) bool {
	for _, flag := range allowed {
		if arg == flag || (strings.HasSuffix(flag, "=") && strings.HasPrefix(arg, flag)) {
			return true
		}
	}

	return false
}

func gitEnvironment(root string) []string {
	held := []string{
		"PATH=" + os.Getenv("PATH"),
		"HOME=" + root,
		"LC_ALL=C",
		"GIT_TERMINAL_PROMPT=0",
		"GIT_CONFIG_GLOBAL=" + os.DevNull,
		"GIT_CONFIG_SYSTEM=" + os.DevNull,
		"GIT_CONFIG_NOSYSTEM=1",
		"GIT_ATTR_NOSYSTEM=1",
		"GIT_CONFIG_COUNT=" + strconv.Itoa(len(gitConfigured)),
	}

	for index, pair := range gitConfigured {
		held = append(held, fmt.Sprintf("GIT_CONFIG_KEY_%d=%s", index, pair[0]), fmt.Sprintf("GIT_CONFIG_VALUE_%d=%s", index, pair[1]))
	}

	return held
}

func (a *Link) gitRunner(env []string, stdin io.Reader) extract.Limited {
	run := *a.Git
	run.Dir = a.Repositories
	run.Watch = ""
	run.Budget = 0
	run.Env = env
	run.Stdin = stdin

	return run
}

func (a *Link) repository(named string) (string, error) {
	if !repositoryNumber.MatchString(named) {
		return "", ErrGitRepository
	}

	return filepath.Join(a.Repositories, named+".git"), nil
}

func (a *Link) prepared(ctx context.Context, dir string) error {
	if info, err := os.Stat(filepath.Join(dir, "objects")); err == nil && info.IsDir() {
		return nil
	}

	if err := os.MkdirAll(a.Repositories, 0o700); err != nil {
		return err
	}

	run := a.gitRunner(gitEnvironment(a.Repositories), nil)

	_, err := run.Run(ctx, GitRunIn, a.GitProgram, "init", "--bare", "--quiet", "--initial-branch=main", dir)

	return err
}

func (a *Link) gitDelete(wanted Gitting) error {
	if err := a.gitReady(); err != nil {
		return err
	}

	dir, err := a.repository(wanted.Repository)
	if err != nil {
		return err
	}

	return os.RemoveAll(dir)
}

func gitCapped(err error) error {
	if errors.Is(err, errGitOver) {
		return ErrGitOutput
	}

	return err
}

var errGitOver = errors.New("over")

type limited struct {
	to   io.Writer
	most int64
	sent int64
}

func (l *limited) Write(p []byte) (int, error) {
	l.sent += int64(len(p))
	if l.sent > l.most {
		return 0, errGitOver
	}

	return l.to.Write(p)
}

type chunked struct {
	ctx     context.Context
	link    *Link
	request string
	held    []byte
	seq     int
	sent    int64
}

func (c *chunked) Write(p []byte) (int, error) {
	written := len(p)

	for len(p) > 0 {
		room := cap(c.held) - len(c.held)
		taken := min(room, len(p))
		c.held = append(c.held, p[:taken]...)
		p = p[taken:]

		if len(c.held) == cap(c.held) {
			if err := c.flush(); err != nil {
				return 0, err
			}
		}
	}

	return written, nil
}

func (c *chunked) flush() error {
	if len(c.held) == 0 {
		return nil
	}

	chunk := Chunk{Request: c.request, Seq: c.seq, Data: base64.StdEncoding.EncodeToString(c.held)}
	if err := c.link.wire.perform(c.ctx, "chunk", chunk); err != nil {
		return err
	}

	c.sent += int64(len(c.held))
	c.seq++
	c.held = c.held[:0]

	return nil
}
