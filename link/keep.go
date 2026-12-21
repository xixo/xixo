package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"log/slog"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"slices"
	"sync"
	"time"

	"github.com/xixo/xixo/link/internal/extract"
	"github.com/xixo/xixo/link/internal/phone"
	"github.com/xixo/xixo/link/internal/state"
)

const (
	keptEvery  = 15 * time.Minute
	keptBudget = 16 << 30
)

var (
	errKeepTakes = errors.New("keep takes messages or calls, then on or off")
	errKeepOnMac = errors.New("xixo link keeps messages and calls only on a Mac, where Messages and FaceTime hold them")
)

func keptRoot(stateDir string) string {
	root, err := filepath.Abs(filepath.Join(stateDir, "kept"))
	if err != nil {
		return filepath.Join(stateDir, "kept")
	}

	return root
}

func keptFolder(kind string) string {
	if kind == state.KeepCalls {
		return phone.CallsFolder
	}

	return phone.MessagesFolder
}

func keptFolders(stateDir string, config *state.Config) []string {
	held := []string{}

	if runtime.GOOS != "darwin" {
		return held
	}

	for _, kind := range state.Kept {
		if !slices.Contains(config.Keep, kind) {
			continue
		}

		path := filepath.Join(keptRoot(stateDir), keptFolder(kind))
		if os.MkdirAll(path, 0o700) == nil {
			held = append(held, path)
		}
	}

	return held
}

func keeps(ctx context.Context, configPath, stateDir string, words []string, stdout io.Writer) error {
	if len(words) != 2 || !slices.Contains(state.Kept, words[0]) || (words[1] != "on" && words[1] != "off") {
		return errKeepTakes
	}

	kind, on := words[0], words[1] == "on"

	if on && runtime.GOOS != "darwin" {
		return errKeepOnMac
	}

	config, err := state.LoadConfig(configPath)
	if err != nil {
		return err
	}

	kinds := []string{}

	for _, known := range state.Kept {
		if (known == kind && on) || (known != kind && slices.Contains(config.Keep, known)) {
			kinds = append(kinds, known)
		}
	}

	if err := state.Keeping(configPath, kinds); err != nil {
		return err
	}

	if !on {
		if err := (phone.Keeper{Out: keptRoot(stateDir)}).Forget(keptFolder(kind)); err != nil {
			return err
		}

		fmt.Fprintf(stdout, "xixo link no longer keeps your %s, and the copies on this Mac are removed.\n", kind)
		fmt.Fprintln(stdout, "xixo puts the folder away the next time this Mac connects.")
	} else {
		fmt.Fprintf(stdout, "xixo link keeps your %s. Only you see them in xixo.\n", kind)
		fmt.Fprintln(stdout, "macOS guards them, so give xixo link Full Disk Access:")
		fmt.Fprintln(stdout, "System Settings, Privacy & Security, Full Disk Access, then turn on xixo-link.")
	}

	restarted(ctx, stdout)

	return nil
}

var restarted = func(ctx context.Context, stdout io.Writer) {
	if runtime.GOOS != "darwin" {
		return
	}

	service := fmt.Sprintf("gui/%d/%s", os.Getuid(), launchLabel)
	if exec.CommandContext(ctx, "launchctl", "kickstart", "-k", service).Run() != nil {
		fmt.Fprintln(stdout, "Restart xixo link for the change to apply.")
	}
}

func keeping(ctx context.Context, stateDir, work string, kinds []string, run extract.Runner, log *slog.Logger) func() []string {
	if runtime.GOOS != "darwin" || len(kinds) == 0 {
		return nil
	}

	home, err := os.UserHomeDir()
	if err != nil {
		return nil
	}

	var guard sync.Mutex

	trouble := map[string]string{}
	keeper := phone.Keeper{Home: home, Out: keptRoot(stateDir), Work: work, Run: extract.Within(run, work, keptBudget)}

	pass := func() {
		os.MkdirAll(work, 0o700)
		defer os.RemoveAll(work)

		for _, kind := range kinds {
			changed, err := 0, error(nil)

			if kind == state.KeepCalls {
				changed, err = keeper.Calls(ctx)
			} else {
				changed, err = keeper.Messages(ctx)
			}

			guard.Lock()

			switch {
			case err == nil:
				delete(trouble, kind)
			case errors.Is(err, fs.ErrPermission):
				trouble[kind] = fmt.Sprintf("macOS does not let xixo link read your %s. Give xixo-link Full Disk Access in System Settings, under Privacy & Security.", kind)
			default:
				trouble[kind] = fmt.Sprintf("xixo link could not read your %s: %v", kind, err)
			}

			guard.Unlock()

			if err != nil {
				log.Warn("keeping failed", "kind", kind, "error", err)
			} else if changed > 0 {
				log.Info("kept", "kind", kind, "files", changed)
			}
		}
	}

	go func() {
		ticker := time.NewTicker(keptEvery)
		defer ticker.Stop()

		for {
			pass()

			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
			}
		}
	}()

	return func() []string {
		guard.Lock()
		defer guard.Unlock()

		held := []string{}

		for _, kind := range kinds {
			if said, ok := trouble[kind]; ok {
				held = append(held, said)
			}
		}

		return held
	}
}
