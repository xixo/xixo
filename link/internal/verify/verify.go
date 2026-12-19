package verify

import (
	"encoding/hex"
	"errors"
	"fmt"
	"regexp"
	"strings"

	"github.com/sigstore/sigstore-go/pkg/bundle"
	"github.com/sigstore/sigstore-go/pkg/root"
	sigstore "github.com/sigstore/sigstore-go/pkg/verify"
	"github.com/xixo/xixo/link/internal/release"
)

const (
	Issuer     = "https://token.actions.githubusercontent.com"
	Provenance = "https://slsa.dev/provenance/v1"
	Hosted     = "github-hosted"
	Branch     = "refs/heads/main"
	MostBundle = 1 << 20
)

var (
	ErrUnsigned = errors.New("no attestation checks out for this build")
	digestShape = regexp.MustCompile(`^sha256:[0-9a-f]{64}$`)
	repoShape   = regexp.MustCompile(`^[a-z0-9-]+/[a-z0-9._-]+$`)
	fileShape   = regexp.MustCompile(`^[a-z0-9-]+\.yml$`)
)

type Signer struct {
	Repository string
	Workflows  []string
}

type Checker struct {
	Trusted root.TrustedMaterial
}

func (s Signer) Valid() error {
	if !repoShape.MatchString(s.Repository) || len(s.Workflows) == 0 {
		return fmt.Errorf("signer %q names no repository and workflow", s.Repository)
	}

	for _, workflow := range s.Workflows {
		if !fileShape.MatchString(workflow) {
			return fmt.Errorf("signer %q names the workflow %q, which is not a file name", s.Repository, workflow)
		}
	}

	return nil
}

func (s Signer) san() string {
	quoted := make([]string, len(s.Workflows))
	for i, workflow := range s.Workflows {
		quoted[i] = regexp.QuoteMeta(workflow)
	}

	return "^" + regexp.QuoteMeta("https://github.com/"+s.Repository+"/.github/workflows/") +
		"(" + strings.Join(quoted, "|") + ")" + regexp.QuoteMeta("@"+Branch) + "$"
}

func (c *Checker) Check(raw []byte, digest string, signer Signer) (string, error) {
	if err := signer.Valid(); err != nil {
		return "", err
	}

	if !digestShape.MatchString(digest) {
		return "", fmt.Errorf("%q is not a sha256 digest", digest)
	}

	if len(raw) > MostBundle {
		return "", fmt.Errorf("%w: the bundle is larger than %d bytes", ErrUnsigned, MostBundle)
	}

	held := &bundle.Bundle{}
	if err := held.UnmarshalJSON(raw); err != nil {
		return "", fmt.Errorf("%w: %v", ErrUnsigned, err)
	}

	verifier, err := sigstore.NewVerifier(c.Trusted,
		sigstore.WithSignedCertificateTimestamps(1),
		sigstore.WithTransparencyLog(1),
		sigstore.WithObserverTimestamps(1))
	if err != nil {
		return "", err
	}

	identity, err := sigstore.NewShortCertificateIdentity(Issuer, "", "", signer.san())
	if err != nil {
		return "", err
	}

	sum, _ := hex.DecodeString(strings.TrimPrefix(digest, "sha256:"))

	result, err := verifier.Verify(held, sigstore.NewPolicy(
		sigstore.WithArtifactDigest("sha256", sum),
		sigstore.WithCertificateIdentity(identity)))
	if err != nil {
		return "", fmt.Errorf("%w: %v", ErrUnsigned, err)
	}

	return commit(result, signer)
}

func commit(result *sigstore.VerificationResult, signer Signer) (string, error) {
	if result.Statement == nil || result.Statement.GetPredicateType() != Provenance {
		return "", fmt.Errorf("%w: the attestation is not SLSA provenance v1", ErrUnsigned)
	}

	if result.Signature == nil || result.Signature.Certificate == nil {
		return "", fmt.Errorf("%w: the attestation carries no certificate", ErrUnsigned)
	}

	held := result.Signature.Certificate
	source := "https://github.com/" + signer.Repository

	switch {
	case held.Issuer != Issuer:
		return "", fmt.Errorf("%w: issued by %q", ErrUnsigned, held.Issuer)
	case held.SourceRepositoryURI != source:
		return "", fmt.Errorf("%w: built from %q, not %s", ErrUnsigned, held.SourceRepositoryURI, source)
	case held.SourceRepositoryRef != Branch:
		return "", fmt.Errorf("%w: built from %q, not %s", ErrUnsigned, held.SourceRepositoryRef, Branch)
	case held.RunnerEnvironment != Hosted:
		return "", fmt.Errorf("%w: built on a %q runner, not a GitHub-hosted one", ErrUnsigned, held.RunnerEnvironment)
	}

	return held.SourceRepositoryDigest, nil
}

func (c *Checker) Release(bundle, raw []byte, signer Signer) (release.Release, error) {
	built, err := c.Check(bundle, "sha256:"+release.Sum(raw), signer)
	if err != nil {
		return release.Release{}, err
	}

	held, err := release.Parse(raw)
	if err != nil {
		return release.Release{}, fmt.Errorf("%w: %v", ErrUnsigned, err)
	}

	if held.Revision != built {
		return release.Release{}, fmt.Errorf("%w: the release names %s, and CI signed %s", ErrUnsigned, held.Revision, built)
	}

	return held, nil
}
