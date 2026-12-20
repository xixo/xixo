package main

import (
	"bytes"
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"testing"

	"github.com/xixo/xixo/link/internal/asking"
	"github.com/xixo/xixo/link/internal/state"
)

func TestAskTurnsOnAndOffInTheConfigItIsGiven(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	if _, err := state.Setup(path, "https://xixo.example.com", "https://id.example.com", []string{t.TempDir()}); err != nil {
		t.Fatal(err)
	}

	before, _ := os.ReadFile(path)
	err := command(t.Context(), []string{"ask", "on", "--config", path}, strings.NewReader(""), &bytes.Buffer{})

	if runtime.GOOS != "darwin" {
		if !errors.Is(err, asking.ErrUnsupported) {
			t.Fatalf("%v", err)
		}

		return
	}

	held, loaded := state.LoadConfig(path)
	if err != nil || loaded != nil || !held.Ask || len(held.Folders) != 1 {
		t.Fatalf("%v %v %+v from %s", err, loaded, held, before)
	}

	if err := command(t.Context(), []string{"ask", "off", "--config", path}, strings.NewReader(""), &bytes.Buffer{}); err != nil {
		t.Fatal(err)
	}

	if held, _ := state.LoadConfig(path); held.Ask {
		t.Error("asking stayed on")
	}
}

func TestAskRefusesAnythingElse(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")

	for _, args := range [][]string{{"ask"}, {"ask", "maybe"}, {"ask", "on", "off"}, {"ask", "dev"}, {"ask", "--config", path, "on"}} {
		if !slices.Contains(args, path) {
			args = append(args, "--config", path)
		}

		if err := command(t.Context(), args, strings.NewReader(""), &bytes.Buffer{}); !errors.Is(err, errAskTakes) {
			t.Errorf("%v gave %v", args, err)
		}
	}
}

func TestDevModeKeepsTheFoldersAndGoesWhenAskingIsOff(t *testing.T) {
	if runtime.GOOS != "darwin" {
		t.Skip("only a Mac opens programs")
	}

	dir, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}

	path := filepath.Join(dir, "config.json")
	if _, err := state.Setup(path, "https://xixo.example.com", "https://id.example.com", []string{dir}); err != nil {
		t.Fatal(err)
	}

	ask := func(words ...string) (*state.Config, error) {
		err := command(t.Context(), append(append([]string{"ask"}, words...), "--config", path), strings.NewReader(""), &bytes.Buffer{})
		held, loaded := state.LoadConfig(path)

		return held, errors.Join(err, loaded)
	}

	if held, err := ask("dev", dir); err != nil || !held.Ask || !slices.Equal(held.AskDev, []string{dir}) {
		t.Fatalf("%v %+v", err, held)
	}

	if _, err := ask("dev", filepath.Join(dir, "missing")); err == nil {
		t.Error("a missing folder was kept")
	}

	if held, err := ask("dev", "off"); err != nil || !held.Ask || held.AskDev != nil {
		t.Errorf("%v %+v", err, held)
	}

	_, _ = ask("dev", dir)
	if held, err := ask("off"); err != nil || held.Ask || held.AskDev != nil {
		t.Errorf("%v %+v", err, held)
	}
}
