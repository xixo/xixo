package update

import (
	"context"
	"errors"
	"fmt"
	"path/filepath"
	"time"

	"github.com/xixo/xixo/link/internal/state"
)

const (
	ShareFile       = "share.json"
	ShareResultFile = "share-result.json"
	ShareWarnedFor  = 24 * time.Hour
)

type Share struct {
	Folder      string    `json:"folder"`
	Writable    bool      `json:"writable"`
	RequestedAt time.Time `json:"requested_at"`
}

func (s Share) Check() error {
	if s.Folder == "" || !filepath.IsAbs(s.Folder) || filepath.Clean(s.Folder) != s.Folder {
		return fmt.Errorf("%q is not a clean absolute folder", s.Folder)
	}

	if s.RequestedAt.IsZero() {
		return errors.New("the share request names no time")
	}

	return nil
}

func (s Share) mode() string {
	if s.Writable {
		return "writable"
	}

	return "read-only"
}

type ShareResult struct {
	Share
	OK    bool      `json:"ok"`
	Error string    `json:"error,omitempty"`
	At    time.Time `json:"at"`
}

func (r *Requester) Share(_ context.Context, asked Share) error {
	asked.RequestedAt = time.Now().UTC()

	if err := Write(filepath.Join(r.Dir, ShareFile), asked, 0o644); err != nil {
		return err
	}

	return r.ring()
}

func (r *Requester) shareWarnings() []string {
	if r.Results == "" {
		return nil
	}

	told := ShareResult{}
	if Read(filepath.Join(r.Results, ShareResultFile), &told) != nil || told.OK || told.Error == "" {
		return nil
	}

	if time.Since(told.At) > ShareWarnedFor {
		return nil
	}

	return []string{fmt.Sprintf("xixo link could not share %s %s: %s", told.Folder, told.mode(), told.Error)}
}

func (s *Stager) Share(_ context.Context, asked Share) error {
	if s.Config == "" {
		return errors.New("xixo link does not know where its configuration is")
	}

	if _, err := state.Share(s.Config, asked.Folder, asked.Writable); err != nil {
		return err
	}

	if s.Restart != nil {
		s.Restart()
	}

	return nil
}

func (u *Updater) shared(ctx context.Context) {
	asked := Share{}
	if Read(filepath.Join(u.Requests, ShareFile), &asked) != nil || asked.Check() != nil || u.shareHandled(asked) {
		return
	}

	err := u.share(ctx, asked)
	if err != nil {
		u.log().Warn("xixo link could not change what it shares", "folder", asked.Folder, "writable", asked.Writable, "error", err)
	} else {
		u.log().Info("xixo link shares a folder "+asked.mode()+" now", "folder", asked.Folder)
	}

	u.recordShare(asked, err)
}

func (u *Updater) share(ctx context.Context, asked Share) error {
	if _, err := state.Share(u.Config(), asked.Folder, asked.Writable); err != nil {
		return err
	}

	current := u.Pointed(Current)
	if current == "" {
		return errors.New("no release is current, so the service unit cannot be rendered")
	}

	if _, err := u.Render(current); err != nil {
		return err
	}

	if err := u.Reload(ctx); err != nil {
		return err
	}

	return u.Restart(ctx)
}

func (u *Updater) shareHandled(asked Share) bool {
	if u.Results == "" {
		return false
	}

	told := ShareResult{}
	if Read(filepath.Join(u.Results, ShareResultFile), &told) != nil {
		return false
	}

	return told.Folder == asked.Folder && told.Writable == asked.Writable && told.RequestedAt.Equal(asked.RequestedAt)
}

func (u *Updater) recordShare(asked Share, err error) {
	if u.Results == "" {
		return
	}

	told := ShareResult{Share: asked, OK: err == nil, At: u.Now().UTC()}
	if err != nil {
		told.Error = err.Error()
	}

	if werr := Write(filepath.Join(u.Results, ShareResultFile), told, 0o644); werr != nil {
		u.log().Warn("the share's result could not be kept", "error", werr)
	}
}
