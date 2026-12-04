package config

import (
	"encoding/json"
	"errors"
	"fmt"
	"net/url"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"
)

type Config struct {
	Sites     []string   `json:"sites"`
	Apps      []string   `json:"apps"`
	Schedules []Schedule `json:"schedules"`
}

func Default() Config {
	return Config{
		Sites: []string{
			"youtube.com", "instagram.com", "x.com", "twitter.com",
			"facebook.com", "tiktok.com", "reddit.com",
		},
		Apps:      []string{},
		Schedules: []Schedule{},
	}
}

func Load(path string) (Config, error) {
	b, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		cfg := Default()
		return cfg, Save(path, cfg)
	}
	if err != nil {
		return Default(), fmt.Errorf("reading %s: %w (using defaults)", path, err)
	}
	var cfg Config
	if err := json.Unmarshal(b, &cfg); err != nil {
		backup := fmt.Sprintf("%s.invalid-%s", path, time.Now().Format("20060102-150405"))
		if rerr := os.Rename(path, backup); rerr != nil {
			return Default(), fmt.Errorf("invalid config at %s: %w; could not move it aside: %v (using defaults)", path, err, rerr)
		}
		cfg = Default()
		if serr := Save(path, cfg); serr != nil {
			return cfg, fmt.Errorf("invalid config at %s: %w; moved to %s; saving defaults: %v", path, err, backup, serr)
		}
		return cfg, fmt.Errorf("invalid config at %s: %w; moved to %s and started with defaults", path, err, backup)
	}
	if cfg.Sites == nil {
		cfg.Sites = []string{}
	}
	if cfg.Apps == nil {
		cfg.Apps = []string{}
	}
	if cfg.Schedules == nil {
		cfg.Schedules = []Schedule{}
	}
	return cfg, nil
}

func Save(path string, cfg Config) error {
	b, err := json.MarshalIndent(cfg, "", "  ")
	if err != nil {
		return err
	}
	return WriteFileAtomic(path, append(b, '\n'), 0o644)
}

func WriteFileAtomic(path string, data []byte, perm os.FileMode) error {
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return err
	}
	tmp, err := os.CreateTemp(dir, "."+filepath.Base(path)+".tmp-*")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if _, err := tmp.Write(data); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Chmod(perm); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(tmp.Name(), path)
}

func NormalizeSite(s string) (string, error) {
	s = strings.TrimSpace(strings.ToLower(s))
	if s == "" {
		return "", errors.New("empty site")
	}
	if !strings.Contains(s, "://") {
		s = "http://" + s
	}
	u, err := url.Parse(s)
	if err != nil || u.Hostname() == "" {
		return "", fmt.Errorf("invalid site: %q", s)
	}
	host := strings.TrimPrefix(u.Hostname(), "www.")
	if !strings.Contains(host, ".") || strings.ContainsAny(host, " \t#") {
		return "", fmt.Errorf("invalid site: %q", host)
	}
	return host, nil
}

func NormalizeApp(s string) (string, error) {
	s = strings.TrimSpace(s)
	if s == "" {
		return "", errors.New("empty app")
	}
	if strings.HasPrefix(s, "/") {
		return strings.TrimSuffix(s, "/"), nil
	}
	return strings.TrimSuffix(s, ".app"), nil
}

func Add(list []string, item string) []string {
	if slices.ContainsFunc(list, func(x string) bool { return strings.EqualFold(x, item) }) {
		return list
	}
	return append(list, item)
}

func Remove(list []string, item string) ([]string, bool) {
	i := slices.IndexFunc(list, func(x string) bool { return strings.EqualFold(x, item) })
	if i < 0 {
		return list, false
	}
	return slices.Delete(list, i, i+1), true
}
