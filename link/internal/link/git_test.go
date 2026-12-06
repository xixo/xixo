package link

import (
	"bufio"
	"bytes"
	"context"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"net/textproto"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"sync"
	"testing"

	"github.com/xixo/xixo/link/internal/extract"
	"github.com/xixo/xixo/link/internal/folders"
	"github.com/xixo/xixo/link/internal/machine"
)

func gitLink(t *testing.T, shared []folders.Shared) *Link {
	t.Helper()

	program, err := exec.LookPath("git")
	if err != nil {
		t.Skip("git is not installed")
	}

	root := filepath.Join(t.TempDir(), "repositories")
	if err := os.MkdirAll(root, 0o700); err != nil {
		t.Fatal(err)
	}

	return &Link{Folders: folders.New(shared), Repositories: root, Git: &extract.Limited{}, GitProgram: program, Chunk: ChunkSize}
}

func serveGit(t *testing.T, held *Link) string {
	t.Helper()

	var lock sync.Mutex
	staged := map[string][]byte{}
	served := 0

	before := gitUploaded
	gitUploaded = func(_ context.Context, _ *Link, upload string, _ int64) (io.ReadCloser, error) {
		lock.Lock()
		defer lock.Unlock()

		return io.NopCloser(bytes.NewReader(staged[upload])), nil
	}
	t.Cleanup(func() { gitUploaded = before })

	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		repository, path, _ := strings.Cut(strings.TrimPrefix(r.URL.Path, "/"), ".git/")
		body, _ := io.ReadAll(r.Body)

		lock.Lock()
		served++
		upload := "u" + strconv.Itoa(served)
		staged[upload] = body
		lock.Unlock()

		wanted := Gitting{
			Repository: repository, Do: "serve", Method: r.Method, Path: path, Service: r.URL.Query().Get("service"),
			ContentType: r.Header.Get("Content-Type"), Encoding: r.Header.Get("Content-Encoding"),
			Protocol: r.Header.Get("Git-Protocol"), User: "someone", Upload: upload, Size: int64(len(body)),
		}

		out := &bytes.Buffer{}
		if err := held.gitted(r.Context(), wanted, out); err != nil {
			http.Error(w, err.Error(), http.StatusForbidden)

			return
		}

		reader := bufio.NewReader(out)
		header, err := textproto.NewReader(reader).ReadMIMEHeader()
		if err != nil && !errors.Is(err, io.EOF) {
			http.Error(w, err.Error(), http.StatusBadGateway)

			return
		}

		status := http.StatusOK
		if said := header.Get("Status"); said != "" {
			status, _ = strconv.Atoi(strings.Fields(said)[0])
		}

		for _, name := range []string{"Content-Type", "Cache-Control", "Expires", "Pragma"} {
			if value := header.Get(name); value != "" {
				w.Header().Set(name, value)
			}
		}

		w.WriteHeader(status)
		io.Copy(w, reader)
	}))
	t.Cleanup(server.Close)

	return server.URL
}

func gitIn(t *testing.T, dir string, args ...string) string {
	t.Helper()

	command := exec.Command("git", args...)
	command.Dir = dir
	command.Env = append(os.Environ(), "GIT_CONFIG_GLOBAL="+os.DevNull, "GIT_CONFIG_NOSYSTEM=1", "GIT_TERMINAL_PROMPT=0",
		"GIT_AUTHOR_NAME=test", "GIT_AUTHOR_EMAIL=test@example.invalid", "GIT_COMMITTER_NAME=test", "GIT_COMMITTER_EMAIL=test@example.invalid")

	said, err := command.CombinedOutput()
	if err != nil {
		t.Fatalf("git %v: %v\n%s", args, err, said)
	}

	return string(said)
}

func TestARepositoryOnTheMachineTakesAPushAndServesAClone(t *testing.T) {
	held := gitLink(t, nil)
	url := serveGit(t, held)

	work := t.TempDir()
	gitIn(t, work, "init", "--quiet", "--initial-branch=main")
	os.WriteFile(filepath.Join(work, "README.md"), []byte("# Notes\n"), 0o600)
	gitIn(t, work, "add", ".")
	gitIn(t, work, "commit", "--quiet", "-m", "first")
	gitIn(t, work, "push", "--quiet", url+"/7.git", "main")

	clone := filepath.Join(t.TempDir(), "clone")
	gitIn(t, t.TempDir(), "clone", "--quiet", url+"/7.git", clone)

	if said, _ := os.ReadFile(filepath.Join(clone, "README.md")); string(said) != "# Notes\n" {
		t.Fatalf("the clone holds %q", said)
	}

	out := &bytes.Buffer{}
	if err := held.gitted(context.Background(), Gitting{Repository: "7", Do: "run", Args: []string{"for-each-ref", "--format=%(refname)"}}, out); err != nil {
		t.Fatal(err)
	}

	if out.String() != "refs/heads/main\n" {
		t.Fatalf("refs %q", out)
	}

	if _, err := os.Stat(filepath.Join(held.Repositories, "7.git", "objects")); err != nil {
		t.Fatalf("the repository is not under the link's repositories: %v", err)
	}
}

func TestAPushToXixosOwnRefsIsRefused(t *testing.T) {
	held := gitLink(t, nil)
	url := serveGit(t, held)

	work := t.TempDir()
	gitIn(t, work, "init", "--quiet", "--initial-branch=main")
	gitIn(t, work, "commit", "--quiet", "--allow-empty", "-m", "first")

	command := exec.Command("git", "push", url+"/8.git", "main:refs/xixo/head")
	command.Dir = work
	command.Env = append(os.Environ(), "GIT_CONFIG_GLOBAL="+os.DevNull, "GIT_TERMINAL_PROMPT=0")

	if said, err := command.CombinedOutput(); err == nil || !strings.Contains(string(said), "hidden ref") {
		t.Fatalf("push said %v: %s", err, said)
	}
}

func TestOnlyTheGitCommandsXixoNeedsRun(t *testing.T) {
	refused := [][]string{
		{},
		{"config", "core.fsmonitor", "touch /tmp/owned"},
		{"diff", "--output=/tmp/owned", "a", "b"},
		{"cat-file", "--batch"},
		{"ls-tree", "--format=%(path)", "HEAD"},
		{"rev-parse", "--git-dir=/etc"},
		{"update-ref", "-d", "refs/heads/main"},
		{"ls-tree", "-r", "HEAD", "bad\x00path"},
	}

	for _, args := range refused {
		if _, err := gitAllowed(args); !errors.Is(err, ErrGitAsked) {
			t.Errorf("%q was let through: %v", args, err)
		}
	}

	allowed, err := gitAllowed([]string{"diff", "--name-status", "--no-renames", "-z", "a", "b", "--", "-odd-name"})
	if err != nil {
		t.Fatal(err)
	}

	if !slices.Equal(allowed[:3], []string{"diff", "--no-ext-diff", "--no-textconv"}) {
		t.Fatalf("diff runs as %q", allowed)
	}

	if _, err := gitAllowed([]string{"for-each-ref", "--format=%(objectname) %(refname)"}); err != nil {
		t.Fatal(err)
	}
}

func TestARepositoryIsNamedByItsNumberAndServedOnlyToSmartHTTP(t *testing.T) {
	held := gitLink(t, nil)
	ctx := context.Background()

	for _, named := range []string{"", "0", "../etc", "7.git", "-1", "12345678901234567890"} {
		if err := held.gitted(ctx, Gitting{Repository: named, Do: "init"}, io.Discard); !errors.Is(err, ErrGitRepository) {
			t.Errorf("%q: %v", named, err)
		}
	}

	served := []Gitting{
		{Path: "info/refs", Method: "GET", Service: "git-upload-archive"},
		{Path: "info/refs", Method: "POST", Service: "git-upload-pack"},
		{Path: "HEAD", Method: "GET"},
		{Path: "objects/info/packs", Method: "GET"},
		{Path: "git-upload-pack", Method: "GET"},
		{Path: "info/refs", Method: "GET", Service: "git-upload-pack", Protocol: "version=3"},
		{Path: "info/refs", Method: "GET", Service: "git-upload-pack", User: "a b"},
		{Path: "git-upload-pack", Method: "POST", Encoding: "br"},
	}

	for _, wanted := range served {
		wanted.Repository, wanted.Do = "3", "serve"
		if err := held.gitted(ctx, wanted, io.Discard); !errors.Is(err, ErrGitServed) {
			t.Errorf("%+v: %v", wanted, err)
		}
	}

	if err := held.gitted(ctx, Gitting{Repository: "3", Do: "clone"}, io.Discard); !errors.Is(err, ErrGitAsked) {
		t.Errorf("an unknown do: %v", err)
	}
}

func TestNoGitRunsWhenAWritableSharedFolderHoldsTheRepositories(t *testing.T) {
	held := gitLink(t, nil)
	held.Folders = folders.New([]folders.Shared{{Path: filepath.Dir(held.Repositories), Writable: true}})

	if err := held.gitted(context.Background(), Gitting{Repository: "1", Do: "init"}, io.Discard); !errors.Is(err, ErrGitSharedWithin) {
		t.Fatalf("got %v", err)
	}

	if held.greeting(machine.Hello{}).Git {
		t.Fatal("the hello offers git")
	}
}

func TestDeletingARepositoryRemovesItsFolder(t *testing.T) {
	held := gitLink(t, nil)

	if err := held.gitted(context.Background(), Gitting{Repository: "4", Do: "init"}, io.Discard); err != nil {
		t.Fatal(err)
	}

	if err := held.gitDelete(Gitting{Repository: "4"}); err != nil {
		t.Fatal(err)
	}

	if _, err := os.Stat(filepath.Join(held.Repositories, "4.git")); !os.IsNotExist(err) {
		t.Fatalf("the repository is still there: %v", err)
	}
}
