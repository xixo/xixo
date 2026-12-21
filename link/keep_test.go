package main

import (
	"bytes"
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"runtime"
	"testing"

	"github.com/xixo/xixo/link/internal/phone"
	"github.com/xixo/xixo/link/internal/state"
)

func keepConfig(t *testing.T) string {
	t.Helper()

	path := filepath.Join(t.TempDir(), "config.json")
	if err := os.WriteFile(path, []byte(`{"xixo":"https://xixo.example","issuer":"https://id.example","folders":[]}`), 0o600); err != nil {
		t.Fatal(err)
	}

	return path
}

func TestKeepTakesAKindAndASwitch(t *testing.T) {
	saved := restarted
	restarted = func(context.Context, io.Writer) {}

	t.Cleanup(func() { restarted = saved })

	for _, words := range [][]string{{}, {"messages"}, {"photos", "on"}, {"calls", "maybe"}, {"calls", "on", "now"}} {
		if err := keeps(context.Background(), keepConfig(t), t.TempDir(), words, &bytes.Buffer{}); !errors.Is(err, errKeepTakes) {
			t.Errorf("keep %v answered %v", words, err)
		}
	}
}

func TestKeepTurnsEachKindOnAndOffAndRemovesTheCopies(t *testing.T) {
	if runtime.GOOS != "darwin" {
		if err := keeps(context.Background(), keepConfig(t), t.TempDir(), []string{"calls", "on"}, &bytes.Buffer{}); !errors.Is(err, errKeepOnMac) {
			t.Fatalf("keeping off a Mac answered %v", err)
		}

		return
	}

	saved, restarts := restarted, 0
	restarted = func(context.Context, io.Writer) { restarts++ }

	t.Cleanup(func() { restarted = saved })

	config, dir := keepConfig(t), t.TempDir()

	for _, kind := range []string{"calls", "messages"} {
		if err := keeps(context.Background(), config, dir, []string{kind, "on"}, &bytes.Buffer{}); err != nil {
			t.Fatal(err)
		}
	}

	held, err := state.LoadConfig(config)
	if err != nil || len(held.Keep) != 2 || held.Keep[0] != state.KeepMessages {
		t.Fatalf("both kinds on left %v: %v", held.Keep, err)
	}

	folders := keptFolders(dir, held)
	if len(folders) != 2 || filepath.Base(folders[0]) != phone.MessagesFolder || !filepath.IsAbs(folders[1]) {
		t.Fatalf("the kept folders are %v", folders)
	}

	os.WriteFile(filepath.Join(folders[0], "a.md"), []byte("x"), 0o600)

	if err := keeps(context.Background(), config, dir, []string{"messages", "off"}, &bytes.Buffer{}); err != nil {
		t.Fatal(err)
	}

	if _, err := os.Stat(folders[0]); !os.IsNotExist(err) {
		t.Errorf("turning messages off left its copies: %v", err)
	}

	if restarts != 3 {
		t.Errorf("three changes restarted xixo link %d times", restarts)
	}

	if held, _ := state.LoadConfig(config); len(held.Keep) != 1 || held.Keep[0] != state.KeepCalls {
		t.Errorf("turning messages off left %v", held.Keep)
	}
}

func TestAnUnknownKindInTheConfigurationIsRefused(t *testing.T) {
	path := keepConfig(t)
	if err := state.Keeping(path, []string{"photos"}); err != nil {
		t.Fatal(err)
	}

	if _, err := state.LoadConfig(path); err == nil {
		t.Error("a configuration that keeps photos loaded")
	}
}

func TestSetupTakesWhatToKeepBesideTheFolders(t *testing.T) {
	path, shared := filepath.Join(t.TempDir(), "config.json"), t.TempDir()

	if _, err := state.Setup(path, "https://xixo.example", "https://id.example", []string{shared, "keep:calls"}); err != nil {
		t.Fatal(err)
	}

	held, err := state.LoadConfig(path)
	if err != nil || len(held.Folders) != 1 || held.Folders[0].Path != shared || len(held.Keep) != 1 || held.Keep[0] != state.KeepCalls {
		t.Fatalf("setup left folders %v and keep %v: %v", held.Folders, held.Keep, err)
	}

	if _, err := state.Setup(path, "https://xixo.example", "https://id.example", []string{"keep:messages"}); err != nil {
		t.Fatal(err)
	}

	held, _ = state.LoadConfig(path)
	if len(held.Folders) != 1 || len(held.Keep) != 2 || held.Keep[0] != state.KeepMessages {
		t.Errorf("a second setup left folders %v and keep %v", held.Folders, held.Keep)
	}

	if _, err := state.Setup(path, "https://xixo.example", "https://id.example", []string{"keep:photos"}); err == nil {
		t.Error("keep:photos was taken as something to keep or as a folder that exists")
	}
}
