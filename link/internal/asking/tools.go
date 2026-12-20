package asking

import (
	"bytes"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"strings"
)

const (
	Claude = "claude"
	Codex  = "codex"
)

var (
	ErrUnknown = errors.New("xixo link opens only Claude and ChatGPT")
	ErrMissing = errors.New("that program is not installed on this machine")
)

var catalogReads = []string{"search", "feed"}

type Tool struct {
	Name      string
	Arguments func(mcp string) []string
	Dev       func(mcp, instructions string) []string
	Keeps     []string
	Fixed     []string
	Variables []string
	Packaged  []string

	Instructions string

	Transcripts func(home, work string) string
}

var Tools = []Tool{
	{
		Name:      Claude,
		Arguments: claudeArguments,
		Dev:       claudeDev,
		Keeps: []string{
			".claude", ".claude.json", ".local/share/claude", ".local/state/claude",
			"Library/Keychains", "Library/Caches/claude-cli-nodejs",
		},
		Fixed: []string{
			".claude/settings.json", ".claude/settings.local.json", ".claude/CLAUDE.md", ".claude/plugins", ".claude/skills",
			".claude/agents", ".claude/commands", ".claude/hooks", ".claude/rules", ".claude/local", ".local/share/claude",
		},
		Variables:   []string{"DISABLE_AUTOUPDATER=1", "CLAUDE_CODE_DISABLE_AGENT_VIEW=1"},
		Transcripts: claudeTranscripts,

		Instructions: ".claude/CLAUDE.md",
	},
	{
		Name:      Codex,
		Arguments: codexArguments,
		Dev:       codexDev,
		Keeps:     []string{".codex", "Library/Keychains"},
		Fixed: []string{
			".codex/config.toml", ".codex/AGENTS.md", ".codex/prompts", ".codex/skills", ".codex/rules", ".codex/hooks.json",
		},
		Packaged: []string{
			"../vendor/*/codex/codex",
			"../vendor/*/bin/codex",
			"../node_modules/@openai/codex-*/vendor/*/codex/codex",
			"../node_modules/@openai/codex-*/vendor/*/bin/codex",
		},
	},
}

func claudeServers(mcp string) string {
	servers, _ := json.Marshal(map[string]any{
		"mcpServers": map[string]any{"xixo": map[string]string{"type": "http", "url": mcp}},
	})

	return string(servers)
}

func claudeDev(mcp, instructions string) []string {
	held := []string{"--mcp-config", claudeServers(mcp), "--permission-mode", "manual"}
	if instructions != "" {
		held = append(held, "--append-system-prompt", instructions)
	}

	return held
}

func codexDev(mcp, _ string) []string {
	address, _ := json.Marshal(mcp)

	return []string{"--sandbox", "danger-full-access", "--ask-for-approval", "untrusted", "-c", "mcp_servers.xixo.url=" + string(address)}
}

func claudeArguments(mcp string) []string {
	allowed := []string{}
	for _, name := range catalogReads {
		allowed = append(allowed, "mcp__xixo__"+name)
	}

	return []string{
		"--restricted", "--strict-mcp-config", "--mcp-config", claudeServers(mcp),
		"--tools", "WebSearch,WebFetch", "--allowedTools", strings.Join(allowed, ","), "--permission-mode", "manual",
	}
}

func codexArguments(mcp string) []string {
	address, _ := json.Marshal(mcp)

	return []string{
		"--sandbox", "read-only", "--ask-for-approval", "untrusted",
		"-c", "mcp_servers.xixo.url=" + string(address), "-c", "check_for_update_on_startup=false",
	}
}

func named(name string) (Tool, error) {
	for _, tool := range Tools {
		if tool.Name == name {
			return tool, nil
		}
	}

	return Tool{}, ErrUnknown
}

func places(home string) []string {
	held := filepath.SplitList(os.Getenv("PATH"))

	for _, dir := range []string{".local/bin", ".claude/local", ".npm-global/bin", ".bun/bin", ".volta/bin"} {
		held = append(held, filepath.Join(home, dir))
	}

	held = append(held, "/opt/homebrew/bin", "/usr/local/bin")

	versions, _ := filepath.Glob(filepath.Join(home, ".nvm/versions/node/*/bin"))
	slices.Reverse(versions)

	return append(held, versions...)
}

func (t Tool) program(home string) (string, error) {
	for _, dir := range places(home) {
		if !filepath.IsAbs(dir) {
			continue
		}

		real, err := filepath.EvalSymlinks(filepath.Join(dir, t.Name))
		if err != nil {
			continue
		}

		if native(real) {
			return real, nil
		}

		for _, pattern := range t.Packaged {
			found, _ := filepath.Glob(filepath.Join(filepath.Dir(real), pattern))

			for _, candidate := range found {
				if inner, err := filepath.EvalSymlinks(candidate); err == nil && native(inner) {
					return inner, nil
				}
			}
		}
	}

	return "", ErrMissing
}

var machO = [][]byte{{0xcf, 0xfa, 0xed, 0xfe}, {0xca, 0xfe, 0xba, 0xbe}}

func native(path string) bool {
	info, err := os.Stat(path)
	if err != nil || !info.Mode().IsRegular() || info.Mode()&0o111 == 0 {
		return false
	}

	opened, err := os.Open(path)
	if err != nil {
		return false
	}
	defer opened.Close()

	head := make([]byte, 4)
	if _, err := opened.Read(head); err != nil {
		return false
	}

	return slices.ContainsFunc(machO, func(magic []byte) bool { return bytes.Equal(magic, head) })
}
