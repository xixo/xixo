package link

import (
	"context"

	"github.com/xixo/xixo/link/internal/machine"
	"github.com/xixo/xixo/link/internal/update"
)

type Updater interface {
	Mode() string
	Offer(context.Context, update.Target) error
	RollBack(context.Context, update.Target) error
	Share(context.Context, update.Share) error
	Report() update.Report
	Warnings() []string
	Connected() error
}

func (a *Link) greeting(hello machine.Hello) greeting {
	held := greeting{
		Hello: hello, SHA256: a.Identity.SHA256, MacReader: a.Identity.MacReader,
		Protocol: a.Identity.Protocol, Release: a.Identity.Release, Serial: a.Identity.Serial,
		Git: a.gitReady() == nil,
	}

	if a.Updates != nil {
		held.Updates = a.Updates.Mode()
		report := a.Updates.Report()
		held.UpdateResult = report.Result
		held.Releases = report.Held
	}

	return held
}

func (a *Link) connected() {
	if a.Updates == nil {
		return
	}

	if err := a.Updates.Connected(); err != nil {
		a.Log.Warn("xixo link could not note that it connected", "error", err)
	}
}

func (a *Link) updateTo(ctx context.Context, target update.Target) {
	if a.Updates == nil {
		return
	}

	a.work.Add(1)

	go func() {
		defer a.work.Done()

		if err := a.Updates.Offer(ctx, target); err != nil {
			a.Log.Warn("xixo link did not update", "version", target.Version, "error", err)
		}
	}()
}

func (a *Link) rollBackTo(ctx context.Context, target update.Target) {
	if a.Updates == nil {
		return
	}

	a.work.Add(1)

	go func() {
		defer a.work.Done()

		if err := a.Updates.RollBack(ctx, target); err != nil {
			a.Log.Warn("xixo link did not go back", "version", target.Version, "error", err)
		}
	}()
}

func (a *Link) shareTo(ctx context.Context, asked update.Share) {
	if a.Updates == nil {
		return
	}

	if !a.Folders.Shares(asked.Folder) {
		a.Log.Warn("xixo asked this machine to share a folder it does not share", "folder", asked.Folder)

		return
	}

	a.work.Add(1)

	go func() {
		defer a.work.Done()

		if err := a.Updates.Share(ctx, asked); err != nil {
			a.Log.Warn("xixo link did not change what it shares", "folder", asked.Folder, "writable", asked.Writable, "error", err)
		}
	}()
}

func (a *Link) updateWarnings() []string {
	if a.Updates == nil {
		return nil
	}

	return a.Updates.Warnings()
}
