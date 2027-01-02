package rich

import (
	"reflect"
	"testing"
)

func TestMomentsOfALongVideoAreEveryTenMinutes(t *testing.T) {
	if held := moments(4680); !reflect.DeepEqual(held, []float64{600, 1200, 1800, 2400, 3000, 3600, 4200}) {
		t.Fatalf("a 78 minute film: %v", held)
	}

	if held := moments(1200); !reflect.DeepEqual(held, []float64{600}) {
		t.Fatalf("a 20 minute video: %v", held)
	}

	if held := moments(6 * 3600); len(held) != 24 || held[23] != 14400 {
		t.Fatalf("a 6 hour video: %v", held)
	}
}

func TestMomentsOfAShortVideoAreSpreadEvenly(t *testing.T) {
	if held := moments(1199); len(held) != 8 || held[0] != 74.94 {
		t.Fatalf("just under 20 minutes: %v", held)
	}

	if held := moments(20); !reflect.DeepEqual(held, []float64{5, 15}) {
		t.Fatalf("20 seconds: %v", held)
	}

	if held := moments(3); !reflect.DeepEqual(held, []float64{1.5}) {
		t.Fatalf("3 seconds: %v", held)
	}
}
