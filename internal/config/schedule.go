package config

import (
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"slices"
	"strconv"
	"strings"
	"time"
)

const (
	ModeNormal = "normal"
	ModeWait   = "wait"
	ModeDeep   = "deep"
)

func NormalizeMode(s string) (string, error) {
	switch strings.ToLower(strings.TrimSpace(s)) {
	case "", "normal", "easy":
		return ModeNormal, nil
	case "wait", "timeout":
		return ModeWait, nil
	case "deep", "hard":
		return ModeDeep, nil
	}
	return "", fmt.Errorf("invalid mode %q (use normal, wait or deep)", s)
}

func ModeLabel(m string) string {
	switch m {
	case ModeWait:
		return "wait"
	case ModeDeep:
		return "deep focus"
	}
	return "normal"
}

type Schedule struct {
	ID      string `json:"id"`
	Name    string `json:"name"`
	Days    []int  `json:"days"`
	Start   string `json:"start"`
	End     string `json:"end"`
	Mode    string `json:"mode"`
	Enabled bool   `json:"enabled"`
}

func NewID() string {
	b := make([]byte, 4)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

func parseClock(s string) (int, error) {
	h, m, ok := strings.Cut(strings.TrimSpace(s), ":")
	hh, err1 := strconv.Atoi(h)
	mm, err2 := strconv.Atoi(m)
	if !ok || err1 != nil || err2 != nil || hh < 0 || hh > 23 || mm < 0 || mm > 59 {
		return 0, fmt.Errorf("invalid time %q (use HH:MM)", s)
	}
	return hh*60 + mm, nil
}

func (s *Schedule) Validate() error {
	s.Name = strings.TrimSpace(s.Name)
	if s.Name == "" {
		s.Name = "Focus"
	}
	start, err := parseClock(s.Start)
	if err != nil {
		return err
	}
	end, err := parseClock(s.End)
	if err != nil {
		return err
	}
	if start == end {
		return errors.New("start and end cannot be the same")
	}
	s.Start = fmt.Sprintf("%02d:%02d", start/60, start%60)
	s.End = fmt.Sprintf("%02d:%02d", end/60, end%60)
	if len(s.Days) == 0 {
		return errors.New("pick at least one day")
	}
	for _, d := range s.Days {
		if d < 0 || d > 6 {
			return fmt.Errorf("invalid day: %d", d)
		}
	}
	slices.Sort(s.Days)
	s.Days = slices.Compact(s.Days)
	if s.Mode, err = NormalizeMode(s.Mode); err != nil {
		return err
	}
	if s.ID == "" {
		s.ID = NewID()
	}
	return nil
}

func (s Schedule) Window(now time.Time) (start, end time.Time, ok bool) {
	sm, err1 := parseClock(s.Start)
	em, err2 := parseClock(s.End)
	if err1 != nil || err2 != nil {
		return
	}
	for _, back := range []int{0, 1} {
		day := now.AddDate(0, 0, -back)
		if !slices.Contains(s.Days, int(day.Weekday())) {
			continue
		}
		base := time.Date(day.Year(), day.Month(), day.Day(), 0, 0, 0, 0, now.Location())
		st := base.Add(time.Duration(sm) * time.Minute)
		en := base.Add(time.Duration(em) * time.Minute)
		if em <= sm {
			en = en.AddDate(0, 0, 1)
		}
		if !now.Before(st) && now.Before(en) {
			return st, en, true
		}
	}
	return
}
