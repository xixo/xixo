package asking

import (
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
)

const (
	devHome          = "dev"
	mostInstructions = 64 << 10
)

var ErrTooWide = errors.New("dev mode needs a project folder. Your home folder, a folder that holds it, Library, and hidden folders are refused")

var services = []string{
	"com.apple.FSEvents",
	"com.apple.SystemConfiguration.DNSConfiguration",
	"com.apple.SystemConfiguration.configd",
	"com.apple.bsd.dirhelper",
	"com.apple.cfprefsd.agent",
	"com.apple.cfprefsd.daemon",
	"com.apple.logd",
	"com.apple.networkd",
	"com.apple.system.logger",
	"com.apple.system.notification_center",
	"com.apple.system.opendirectoryd.libinfo",
	"com.apple.system.opendirectoryd.membership",
	"com.apple.trustd",
	"com.apple.trustd.agent",
}

var toolchains = []string{
	".asdf", ".bun/bin", ".cargo/bin", ".local/bin", ".local/share/mise", ".npm-global", ".nvm/versions", ".pyenv", ".rbenv",
	".rustup", ".volta", ".config/mise", ".config/mise/config.toml", ".gitconfig", ".config/git/config", ".config/git/ignore", ".config/git/attributes",
}

func DevFolder(home, folder string) error {
	home, err := filepath.EvalSymlinks(home)
	if err != nil {
		return err
	}

	if strings.ContainsFunc(folder, func(letter rune) bool { return letter < ' ' || letter == '"' }) || within(folder, home) {
		return ErrTooWide
	}

	if within(home, folder) {
		first, _, _ := strings.Cut(strings.TrimPrefix(folder, home+"/"), "/")
		if strings.HasPrefix(first, ".") || strings.EqualFold(first, "Library") {
			return ErrTooWide
		}
	}

	return nil
}

func within(folder, path string) bool {
	folder, path = strings.ToLower(folder), strings.ToLower(path)

	return path == folder || strings.HasPrefix(path, strings.TrimSuffix(folder, "/")+"/")
}

func (k *Keeper) dev(tool Tool, program, home string, wanted Opening) (*exec.Cmd, error) {
	if err := DevFolder(home, wanted.Folder); err != nil {
		return nil, err
	}

	if real, err := filepath.EvalSymlinks(wanted.Folder); err != nil || real != wanted.Folder {
		return nil, ErrDev
	}

	own, err := k.devHome()
	if err != nil {
		return nil, err
	}

	if err := os.MkdirAll(filepath.Join(own, scratch), 0o700); err != nil {
		return nil, err
	}

	arguments := append([]string{"-p", devProfile(program, home, own, wanted.Folder), program}, tool.Dev(k.MCP, instructions(home, tool))...)
	command := exec.Command(sandboxExec, append(arguments, wanted.rest()...)...)
	command.Dir = wanted.Folder
	command.Env = append(environment(own, filepath.Join(own, scratch)), tool.Variables...)
	command.Env = append(command.Env,
		"PATH="+strings.Join(append(append([]string{filepath.Join(home, ".local/share/mise/shims")}, places(home)...), systemPath), ":"),
		"GIT_CONFIG_GLOBAL="+filepath.Join(home, ".gitconfig"),
		"MISE_DATA_DIR="+filepath.Join(home, ".local/share/mise"),
		"MISE_CONFIG_DIR="+filepath.Join(home, ".config/mise"),
	)

	return command, nil
}

func (k *Keeper) devHome() (string, error) {
	own := filepath.Join(k.Work+"-"+devHome, "home")
	if err := os.MkdirAll(own, 0o700); err != nil {
		return "", err
	}

	return filepath.EvalSymlinks(own)
}

func instructions(home string, tool Tool) string {
	if tool.Instructions == "" {
		return ""
	}

	opened, err := os.Open(filepath.Join(home, tool.Instructions))
	if err != nil {
		return ""
	}
	defer opened.Close()

	held, err := io.ReadAll(io.LimitReader(opened, mostInstructions))
	if err != nil {
		return ""
	}

	return strings.ReplaceAll(string(held), "\x00", "")
}

func devProfile(program, home, own, folder string) string {
	var held strings.Builder

	git := repository(folder)
	reads := []string{folder, git, own, filepath.Dir(program)}
	for _, name := range toolchains {
		path := filepath.Join(home, name)
		reads = append(reads, path)

		if real, err := filepath.EvalSymlinks(path); err == nil && real != path && DevFolder(home, real) == nil {
			reads = append(reads, real)
		}
	}

	fmt.Fprintf(&held, "(version 1)\n(allow default)\n")
	fmt.Fprintf(&held, "(deny process-exec* (literal \"/usr/bin/open\") (literal \"/usr/bin/security\") (literal \"/bin/launchctl\") (literal \"/usr/bin/osascript\"))\n")
	fmt.Fprintf(&held, "(deny appleevent-send)\n(deny lsopen)\n(deny job-creation)\n")
	fmt.Fprintf(&held, "(deny signal)\n(allow signal (target same-sandbox))\n")
	fmt.Fprintf(&held, "(deny mach-lookup)\n(allow mach-lookup%s)\n", each("global-name", services))
	fmt.Fprintf(&held, "(deny network-outbound (remote unix-socket))\n(allow network-outbound (literal \"/private/var/run/mDNSResponder\")%s)\n", each("subpath", []string{folder, own}))
	fmt.Fprintf(&held, "(deny file-read-data (subpath \"/Users\") (subpath \"/Volumes\") (subpath \"/private/var/root\") (subpath \"/private/var/folders\") (subpath \"/private/tmp\"))\n")
	fmt.Fprintf(&held, "(allow file-read-data (literal \"/Users\")%s)\n", each("subpath", reads))
	fmt.Fprintf(&held, "(deny file-write*)\n")
	fmt.Fprintf(&held, "(allow file-write* (subpath \"/dev\")%s)\n", each("subpath", []string{folder, git, own}))
	fmt.Fprintf(&held, "(deny file-write*%s)\n", each("literal", []string{folder, git, filepath.Join(folder, ".git"), filepath.Join(folder, ".claude"), filepath.Join(folder, ".codex")}))
	fmt.Fprintf(&held, "(deny file-write*%s)\n", each("subpath", []string{
		filepath.Join(folder, ".claude/settings.json"), filepath.Join(folder, ".claude/settings.local.json"), filepath.Join(folder, ".claude/hooks"),
		filepath.Join(folder, ".mcp.json"), filepath.Join(folder, ".codex/config.toml"), filepath.Join(folder, ".codex/hooks.json"),
	}))
	fmt.Fprintf(&held, "(deny file-write* (regex #\"^%s/(.*/)?(config|config\\.worktree|commondir|gitdir|hooks|hooks/.*)$\"))\n", insensitive(git))

	return held.String()
}

func insensitive(path string) string {
	var held strings.Builder

	for _, letter := range path {
		lower, upper := strings.ToLower(string(letter)), strings.ToUpper(string(letter))
		if lower != upper && letter < 128 {
			held.WriteString("[" + lower + upper + "]")
		} else {
			held.WriteString(regexp.QuoteMeta(string(letter)))
		}
	}

	return held.String()
}

func repository(folder string) string {
	git := filepath.Join(folder, ".git")

	said, err := os.ReadFile(git)
	if err != nil {
		return git
	}

	path, found := strings.CutPrefix(strings.TrimSpace(string(said)), "gitdir: ")
	if !found || !filepath.IsAbs(path) || filepath.Base(filepath.Dir(path)) != "worktrees" {
		return git
	}

	shared, err := filepath.EvalSymlinks(filepath.Dir(filepath.Dir(path)))
	if err != nil || filepath.Base(shared) != ".git" {
		return git
	}

	return shared
}
