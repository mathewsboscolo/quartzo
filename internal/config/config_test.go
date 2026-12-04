package config

import (
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestNormalizeSite(t *testing.T) {
	ok := map[string]string{
		"youtube.com":                         "youtube.com",
		"https://www.YouTube.com/watch?v=abc": "youtube.com",
		"  Reddit.com/r/golang ":              "reddit.com",
		"news.ycombinator.com":                "news.ycombinator.com",
	}
	for in, want := range ok {
		if got, err := NormalizeSite(in); err != nil || got != want {
			t.Errorf("NormalizeSite(%q) = %q, %v; want %q", in, got, err, want)
		}
	}
	for _, bad := range []string{"", "localhost", "foo bar"} {
		if _, err := NormalizeSite(bad); err == nil {
			t.Errorf("NormalizeSite(%q) should fail", bad)
		}
	}
}

func TestScheduleWindow(t *testing.T) {
	loc := time.Local
	monday := func(h, m int) time.Time { return time.Date(2026, 12, 7, h, m, 0, 0, loc) }
	s := Schedule{Days: []int{1, 2, 3, 4, 5}, Start: "9:00", End: "12:30", Mode: "deep"}
	if err := s.Validate(); err != nil {
		t.Fatal(err)
	}
	if s.Start != "09:00" || s.Mode != ModeDeep || s.ID == "" {
		t.Fatalf("Validate did not normalize: %+v", s)
	}
	if _, _, ok := s.Window(monday(8, 59)); ok {
		t.Error("08:59 should not be in the window")
	}
	if st, en, ok := s.Window(monday(10, 0)); !ok || !st.Equal(monday(9, 0)) || !en.Equal(monday(12, 30)) {
		t.Errorf("10:00 should be in 09:00–12:30, got %v %v %v", st, en, ok)
	}
	if _, _, ok := s.Window(monday(12, 30)); ok {
		t.Error("12:30 is already outside the window")
	}
	if _, _, ok := s.Window(monday(10, 0).AddDate(0, 0, -1)); ok {
		t.Error("Sunday is not one of the days")
	}

	night := Schedule{Days: []int{5}, Start: "22:00", End: "02:00"}
	if err := night.Validate(); err != nil {
		t.Fatal(err)
	}
	sat1am := time.Date(2026, 12, 12, 1, 0, 0, 0, loc)
	if _, en, ok := night.Window(sat1am); !ok || en.Hour() != 2 {
		t.Errorf("Saturday 01:00 should be in Friday's window, got %v %v", en, ok)
	}
}

func TestInvalidConfigFallsBackToDefaults(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "config.json")
	if err := os.WriteFile(path, []byte(`{"sites": [`), 0o644); err != nil {
		t.Fatal(err)
	}
	cfg, err := Load(path)
	if err == nil {
		t.Error("an invalid config should be reported")
	}
	if len(cfg.Sites) != len(Default().Sites) {
		t.Errorf("expected the default sites, got %v", cfg.Sites)
	}
	kept, _ := filepath.Glob(path + ".invalid-*")
	if len(kept) != 1 {
		t.Errorf("the invalid file should be kept aside, found %v", kept)
	}
	if _, err := Load(path); err != nil {
		t.Errorf("the defaults should have been saved, reloading failed: %v", err)
	}
}

func TestWindowUsesWallClockOnDSTDays(t *testing.T) {
	loc, err := time.LoadLocation("America/New_York")
	if err != nil {
		t.Skip("no tzdata:", err)
	}
	morning := Schedule{Name: "Morning", Days: []int{0}, Start: "09:00", End: "10:00", Mode: ModeNormal, Enabled: true}
	for _, day := range []int{8, 1} {
		month := time.March
		if day == 1 {
			month = time.November
		}
		now := time.Date(2026, month, day, 9, 30, 0, 0, loc)
		st, en, ok := morning.Window(now)
		if !ok || st.Hour() != 9 || st.Minute() != 0 || en.Hour() != 10 {
			t.Errorf("%s: got %v – %v ok=%v, want 09:00 – 10:00", now.Format("Jan 2"), st, en, ok)
		}
	}
}
