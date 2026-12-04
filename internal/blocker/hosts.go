package blocker

import (
	"os"
	"os/exec"
	"path/filepath"
	"strings"

	"github.com/mathewsboscolo/quartzo/internal/config"
)

const (
	markerBegin = "# >>> quartzo: do not edit this block >>>"
	markerEnd   = "# <<< quartzo <<<"
)

var prefixes = []string{"", "www.", "m.", "mobile.", "web."}

var related = map[string][]string{
	"x.com":         {"api.x.com", "api.twitter.com", "abs.twimg.com", "pbs.twimg.com", "video.twimg.com", "t.co"},
	"twitter.com":   {"api.x.com", "api.twitter.com", "abs.twimg.com", "pbs.twimg.com", "video.twimg.com", "t.co"},
	"youtube.com":   {"youtu.be", "youtubei.googleapis.com", "i.ytimg.com", "music.youtube.com"},
	"instagram.com": {"i.instagram.com", "graph.instagram.com", "static.cdninstagram.com"},
	"reddit.com":    {"old.reddit.com", "new.reddit.com", "gql.reddit.com", "gql-fed.reddit.com", "oauth.reddit.com", "redd.it", "i.redd.it", "v.redd.it", "preview.redd.it"},
	"tiktok.com":    {"vm.tiktok.com", "vt.tiktok.com", "webcast.tiktok.com"},
	"facebook.com":  {"graph.facebook.com", "fb.com", "fb.watch"},
	"twitch.tv":     {"gql.twitch.tv", "clips.twitch.tv", "player.twitch.tv"},
	"netflix.com":   {"assets.nflxext.com"},
}

func hostsFor(sites []string) []string {
	seen := map[string]bool{}
	var hosts []string
	add := func(h string) {
		if !seen[h] {
			seen[h] = true
			hosts = append(hosts, h)
		}
	}
	for _, s := range sites {
		for _, p := range prefixes {
			add(p + s)
		}
		for _, r := range related[s] {
			add(r)
		}
	}
	return hosts
}

func renderBlock(sites []string) string {
	var b strings.Builder
	b.WriteString(markerBegin + "\n")
	for _, h := range hostsFor(sites) {
		b.WriteString("0.0.0.0 " + h + "\n")
		b.WriteString(":: " + h + "\n")
	}
	b.WriteString(markerEnd + "\n")
	return b.String()
}

const beginPrefix = "# >>> quartzo"

func stripBlock(content string) string {
	for {
		start := strings.Index(content, beginPrefix)
		if start < 0 {
			return content
		}
		end := strings.Index(content[start:], markerEnd)
		if end < 0 {
			return strings.TrimRight(content[:start], "\n") + "\n"
		}
		end = start + end + len(markerEnd)
		if end < len(content) && content[end] == '\n' {
			end++
		}
		content = content[:start] + content[end:]
	}
}

func ApplyHosts(path string, sites []string) (bool, error) {
	if real, err := filepath.EvalSymlinks(path); err == nil {
		path = real
	}
	cur, err := os.ReadFile(path)
	if err != nil && !os.IsNotExist(err) {
		return false, err
	}
	next := stripBlock(string(cur))
	if len(sites) > 0 {
		if next != "" && !strings.HasSuffix(next, "\n") {
			next += "\n"
		}
		next += renderBlock(sites)
	}
	if next == string(cur) {
		return false, nil
	}
	return true, config.WriteFileAtomic(path, []byte(next), 0o644)
}

func FlushDNS() {
	_ = exec.Command("dscacheutil", "-flushcache").Run()
	_ = exec.Command("killall", "-HUP", "mDNSResponder").Run()
}
