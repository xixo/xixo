package link

import (
	"context"
	"slices"
	"time"

	"github.com/xixo/xixo/link/internal/asking"
)

const offersEvery = 3 * time.Second

func (a *Link) offer() *asking.Offer {
	if a.Asking == nil {
		return nil
	}

	offer := a.Asking.Offer()

	return &offer
}

func sameOffer(before, after *asking.Offer) bool {
	if before == nil || after == nil {
		return before == after
	}

	return before.On == after.On && slices.Equal(before.Found, after.Found) && slices.Equal(before.Dev, after.Dev)
}

func (a *Link) Tell(ctx context.Context, told asking.Told) error {
	return a.wire.perform(ctx, "asked", told)
}

func (a *Link) finishAsking() {
	if a.Asking != nil {
		a.Asking.Finish()
	}
}
