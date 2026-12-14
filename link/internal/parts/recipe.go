package parts

import (
	"errors"
	"fmt"
	"runtime"
	"strconv"
	"strings"
)

const (
	Models            = "models"
	Transcription     = "transcription"
	ArchiveZstd       = "tar.zst"
	ArchiveGzip       = "tgz"
	DefaultPort       = 11440
	TranscriptionPort = 11441
	MostBuild         = 4 << 30
	MostThreads       = 8
	ModelsDir         = "models"
)

type Build struct {
	URL     string
	SHA256  string
	Archive string
	Command string
}

type Model struct {
	URL    string
	SHA256 string
	Size   int64
}

type Recipe struct {
	Name    string
	Kind    string
	Version string
	Builds  map[string]Build
	Health  string
	Port    int
	Args    []string
	Env     []string
	Models  map[string]Model
}

var (
	ErrNoBuild = errors.New("this part has no build for this system and processor")
	ErrNoModel = errors.New("the settings name no model this part can load")
)

var ollama = Recipe{
	Name:    Models,
	Kind:    "ollama",
	Version: "0.40.6",
	Health:  "/api/version",
	Port:    DefaultPort,
	Args:    []string{"serve"},
	Env: []string{
		"OLLAMA_HOST=127.0.0.1:{port}",
		"OLLAMA_MODELS={state}/" + ModelsDir,
		"OLLAMA_ORIGINS=http://127.0.0.1,http://localhost",
	},
	Builds: map[string]Build{
		"linux-amd64": {
			URL:     "https://github.com/ollama/ollama/releases/download/v0.40.6/ollama-linux-amd64.tar.zst",
			SHA256:  "c164ab8b1b28e2a247c29719b8e404c423c5b83ae64c3ab4e59d50c7ff7fc5e0",
			Archive: ArchiveZstd,
			Command: "bin/ollama",
		},
		"linux-arm64": {
			URL:     "https://github.com/ollama/ollama/releases/download/v0.40.6/ollama-linux-arm64.tar.zst",
			SHA256:  "0a279d9428ad17b06fdb7dddf3b059b2c148433585fa3b30676a102fc459bb9f",
			Archive: ArchiveZstd,
			Command: "bin/ollama",
		},
		"darwin-arm64": {
			URL:     "https://github.com/ollama/ollama/releases/download/v0.40.6/ollama-darwin.tgz",
			SHA256:  "b2b55434865a668decb494110d7fd970eed3ecc8837be2872f672ccbb95df974",
			Archive: ArchiveGzip,
			Command: "ollama",
		},
		"darwin-amd64": {
			URL:     "https://github.com/ollama/ollama/releases/download/v0.40.6/ollama-darwin.tgz",
			SHA256:  "b2b55434865a668decb494110d7fd970eed3ecc8837be2872f672ccbb95df974",
			Archive: ArchiveGzip,
			Command: "ollama",
		},
	},
}

var whisper = Recipe{
	Name:    Transcription,
	Kind:    "whisper",
	Version: "1.9.6",
	Health:  "/v1/health",
	Port:    TranscriptionPort,
	Args: []string{
		"--host", "127.0.0.1",
		"--port", "{port}",
		"--model", "{model}",
		"--threads", "{threads}",
		"--request-path", "/v1",
		"--inference-path", "/audio/transcriptions",
	},
	Builds: map[string]Build{
		"linux-amd64": {
			URL:     "https://github.com/xixo/xixo/releases/download/whisper-server-v1.9.6/whisper-server-linux-amd64.tgz",
			SHA256:  "e90a449bbc5da7eb0c668e193ec0aca5feffcaf510a3dc94576a484bb86e79cf",
			Archive: ArchiveGzip,
			Command: "whisper-server",
		},
		"linux-arm64": {
			URL:     "https://github.com/xixo/xixo/releases/download/whisper-server-v1.9.6/whisper-server-linux-arm64.tgz",
			SHA256:  "c7ed3e5cb776496d3e7c4c87a9f68ae90c546c44d4e74bf51d61f4e4cb6ced14",
			Archive: ArchiveGzip,
			Command: "whisper-server",
		},
		"darwin-arm64": {
			URL:     "https://github.com/xixo/xixo/releases/download/whisper-server-v1.9.6/whisper-server-darwin-arm64.tgz",
			SHA256:  "97b2e57295eeafaa09060e9f1ca27258559b56bde7d4c0baf417736f1ebac0dd",
			Archive: ArchiveGzip,
			Command: "whisper-server",
		},
		"darwin-amd64": {
			URL:     "https://github.com/xixo/xixo/releases/download/whisper-server-v1.9.6/whisper-server-darwin-amd64.tgz",
			SHA256:  "ec57f28b058592ce2748c484412ab71cb756251cb587acf63a8d009ed0ce5fb1",
			Archive: ArchiveGzip,
			Command: "whisper-server",
		},
	},
	Models: map[string]Model{
		"ggml-small-q8_0.bin": {
			URL:    "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small-q8_0.bin",
			SHA256: "49c8fb02b65e6049d5fa6c04f81f53b867b5ec9540406812c643f177317f779f",
			Size:   264464607,
		},
	},
}

var Recipes = map[string]Recipe{Models: ollama, Transcription: whisper}

func Known() []string {
	return []string{Models, Transcription}
}

func (r Recipe) Build() (Build, error) {
	return r.BuildFor(runtime.GOOS, runtime.GOARCH)
}

func (r Recipe) BuildFor(goos, goarch string) (Build, error) {
	held, ok := r.Builds[goos+"-"+goarch]
	if !ok {
		return Build{}, fmt.Errorf("%w: %s on %s", ErrNoBuild, goos, goarch)
	}

	return held, nil
}

func (r Recipe) Loads() bool {
	return len(r.Models) > 0
}

func (r Recipe) ModelFor(settings Settings) (string, Model, error) {
	for _, name := range settings.Models {
		if held, ok := r.Models[name]; ok {
			return name, held, nil
		}
	}

	return "", Model{}, fmt.Errorf("%w: %s", ErrNoModel, strings.Join(settings.Models, ", "))
}

func (r Recipe) arguments(settings Settings, state, model string) []string {
	return filled(r.Args, settings, state, model)
}

func (r Recipe) environment(settings Settings, state, model string) []string {
	return filled(r.Env, settings, state, model)
}

func filled(values []string, settings Settings, state, model string) []string {
	replacer := strings.NewReplacer(
		"{port}", strconv.Itoa(settings.Port),
		"{state}", state,
		"{model}", model,
		"{threads}", strconv.Itoa(min(runtime.NumCPU(), MostThreads)),
	)

	held := make([]string, 0, len(values))
	for _, value := range values {
		held = append(held, replacer.Replace(value))
	}

	return held
}
