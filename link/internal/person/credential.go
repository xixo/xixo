package person

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
)

const credentialUser = "xixo"

func (s Store) Credential(ctx context.Context, client *http.Client, action string, in io.Reader, out io.Writer) error {
	asked := map[string]string{}
	scanner := bufio.NewScanner(io.LimitReader(in, mostAnswer))

	for scanner.Scan() {
		name, value, found := strings.Cut(scanner.Text(), "=")
		if !found {
			break
		}

		asked[name] = value
	}

	if err := scanner.Err(); err != nil {
		return err
	}

	if action != "get" {
		return nil
	}

	xixo, err := s.signedInTo(asked["protocol"], asked["host"])
	if err != nil || xixo == "" {
		return err
	}

	token, err := s.Token(ctx, client, xixo)
	if errors.Is(err, ErrNotSignedIn) {
		return fmt.Errorf("the sign-in to %s has ended: run xixo-link login --xixo %s again", xixo, xixo)
	}

	if err != nil {
		return err
	}

	_, err = fmt.Fprintf(out, "username=%s\npassword=%s\n", credentialUser, token)

	return err
}

func (s Store) signedInTo(protocol, host string) (string, error) {
	if protocol == "" || host == "" {
		return "", nil
	}

	logins, err := s.Load()
	if err != nil {
		return "", err
	}

	for xixo := range logins {
		held, err := url.Parse(xixo)
		if err != nil {
			continue
		}

		if strings.EqualFold(held.Scheme, protocol) && strings.EqualFold(held.Host, host) {
			return xixo, nil
		}
	}

	return "", nil
}
