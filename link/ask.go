package main

import (
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"runtime"
	"strings"

	"github.com/xixo/xixo/link/internal/asking"
	"github.com/xixo/xixo/link/internal/link"
	"github.com/xixo/xixo/link/internal/state"
)

var errAskTakes = errors.New("ask takes on, off, dev with the folders to open, or dev off")

func asks(configPath string, words []string, stdout io.Writer) error {
	choice, folders := "", []string{}
	if len(words) > 0 {
		choice, folders = words[0], words[1:]
	}

	if (choice != "dev" || len(folders) == 0) && ((choice != "on" && choice != "off") || len(folders) > 0) {
		return errAskTakes
	}

	if choice == "off" {
		if err := errors.Join(state.AskDev(configPath, nil), state.Ask(configPath, false)); err != nil {
			return err
		}

		fmt.Fprintln(stdout, "Asking is off, and so is dev mode. xixo can no longer open Claude or ChatGPT on this Mac.")

		return nil
	}

	if choice == "dev" && len(folders) == 1 && folders[0] == "off" {
		if err := state.AskDev(configPath, nil); err != nil {
			return err
		}

		fmt.Fprintln(stdout, "Dev mode is off.")

		return nil
	}

	if runtime.GOOS != "darwin" {
		return asking.ErrUnsupported
	}

	if choice == "dev" {
		return dev(configPath, folders, stdout)
	}

	if err := state.Ask(configPath, true); err != nil {
		return err
	}

	fmt.Fprintln(stdout, "Asking is on. The person who linked this Mac can use its Claude and ChatGPT from the Ask page in xixo.")
	fmt.Fprintln(stdout, "Questions go to Anthropic or OpenAI, and use the account signed in on this Mac.")

	return nil
}

func dev(configPath string, folders []string, stdout io.Writer) error {
	held := []string{}

	for _, folder := range folders {
		path, err := filepath.Abs(folder)
		if err != nil {
			return err
		}

		if path, err = filepath.EvalSymlinks(path); err != nil {
			return err
		}

		info, err := os.Stat(path)
		if err != nil {
			return err
		}

		if !info.IsDir() {
			return fmt.Errorf("%s is not a folder", path)
		}

		home, err := os.UserHomeDir()
		if err != nil {
			return err
		}

		if err := asking.DevFolder(home, path); err != nil {
			return fmt.Errorf("%s: %w", path, err)
		}

		held = append(held, path)
	}

	if err := errors.Join(state.AskDev(configPath, held), state.Ask(configPath, true)); err != nil {
		return err
	}

	fmt.Fprintf(stdout, "Dev mode is on for %s.\n", strings.Join(held, ", "))
	fmt.Fprintln(stdout, "The person who linked this Mac, signed in as an administrator, can have Claude and ChatGPT run commands")
	fmt.Fprintln(stdout, "and change files there from the Ask page. A sandbox keeps them out of your other files.")
	fmt.Fprintln(stdout, "Turn it off with: ask dev off")

	return nil
}

func asker(configPath, stateDir string, config *state.Config, running *link.Link) *asking.Keeper {
	home, err := os.UserHomeDir()
	if err != nil {
		return nil
	}

	return &asking.Keeper{
		MCP:  config.Resource(),
		Work: filepath.Join(stateDir, "ask"),
		Home: home,
		Allowed: func() bool {
			held, err := state.LoadConfig(configPath)

			return err == nil && held.Ask
		},
		Folders: func() []string {
			held, err := state.LoadConfig(configPath)
			if err != nil || held.AskDev == nil {
				return []string{}
			}

			return held.AskDev
		},
		Send: running.Tell,
		Log:  running.Log,
	}
}
