package blocker

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestApplyHostsPreservesAndIsIdempotent(t *testing.T) {
	p := filepath.Join(t.TempDir(), "hosts")
	orig := "127.0.0.1 localhost\n::1 localhost\n"
	os.WriteFile(p, []byte(orig), 0o644)

	changed, err := ApplyHosts(p, []string{"youtube.com"})
	if err != nil || !changed {
		t.Fatalf("apply: changed=%v err=%v", changed, err)
	}
	b, _ := os.ReadFile(p)
	got := string(b)
	if !strings.HasPrefix(got, orig) || !strings.Contains(got, "0.0.0.0 www.youtube.com") {
		t.Fatalf("unexpected content:\n%s", got)
	}
	if changed, _ := ApplyHosts(p, []string{"youtube.com"}); changed {
		t.Fatal("second apply should change nothing")
	}
	if changed, _ := ApplyHosts(p, nil); !changed {
		t.Fatal("clearing should change the file")
	}
	b, _ = os.ReadFile(p)
	if string(b) != orig {
		t.Fatalf("hosts was not restored:\n%q", b)
	}
}

func TestApplyHostsFollowsSymlink(t *testing.T) {
	dir := t.TempDir()
	real := filepath.Join(dir, "real")
	link := filepath.Join(dir, "link")
	os.WriteFile(real, []byte("x\n"), 0o644)
	os.Symlink(real, link)
	if _, err := ApplyHosts(link, []string{"a.com"}); err != nil {
		t.Fatal(err)
	}
	if fi, _ := os.Lstat(link); fi.Mode()&os.ModeSymlink == 0 {
		t.Fatal("symlink was replaced")
	}
}

func TestMatchApp(t *testing.T) {
	rules := []string{"Slack", "/Applications/Discord.app", "WhatsApp", "Messages"}
	cases := map[string]bool{
		"/Applications/Slack.app/Contents/MacOS/Slack":                                             true,
		"/Applications/Slack.app/Contents/Frameworks/Slack Helper.app/Contents/MacOS/Slack Helper": true,
		"/Applications/Discord.app/Contents/MacOS/Discord":                                         true,
		"/Applications/Discord.app/Contents/PlugIns/Widget.appex/Contents/MacOS/Widget":            false,
		"/Applications/Slacker.app/Contents/MacOS/Slacker":                                         false,
		"/System/Applications/Mail.app/Contents/MacOS/Mail":                                        false,
		"/usr/local/bin/slack":                               true,
		"/Applications/WhatsApp.app/Contents/MacOS/WhatsApp": true,
		"/Applications/WhatsApp.app/Contents/PlugIns/ServiceExtension.appex/Contents/MacOS/ServiceExtension":          false,
		"/System/Applications/Messages.app/Contents/MacOS/Messages":                                                   true,
		"/System/Applications/Messages.app/Contents/Extensions/MessagesActionExtension.appex/Contents/MacOS/Messages": false,
		"/Applications/Slack.app/Contents/Library/LoginItems/Slack Login.app/Contents/MacOS/Slack Login":              false,
		"/Applications/Slack.app/Contents/XPCServices/Updater.xpc/Contents/MacOS/Updater":                             false,
	}
	for path, want := range cases {
		if _, got := MatchApp(path, rules); got != want {
			t.Errorf("MatchApp(%q) = %v, want %v", path, got, want)
		}
	}
}

func TestHostsForAddsRelatedDomainsOnce(t *testing.T) {
	hosts := hostsFor([]string{"x.com", "twitter.com", "example.org"})
	count := map[string]int{}
	for _, h := range hosts {
		count[h]++
	}
	for _, want := range []string{"x.com", "www.x.com", "api.x.com", "abs.twimg.com", "twitter.com", "example.org", "www.example.org"} {
		if count[want] != 1 {
			t.Errorf("%s appears %d times, want 1", want, count[want])
		}
	}
	if count["api.example.org"] != 0 {
		t.Error("unknown sites should not get related domains")
	}
}

func TestIsBrowserNetworkProcess(t *testing.T) {
	const net = " --type=utility --utility-sub-type=network.mojom.NetworkService --service-sandbox-type=network"
	cases := map[string]bool{
		"/Applications/Dia.app/Contents/Frameworks/ArcCore.framework/Helpers/Browser Helper.app/Contents/MacOS/Browser Helper" + net:                                                                       true,
		"/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper" + net:                                 true,
		"/Applications/Spotify.app/Contents/Frameworks/Spotify Helper.app/Contents/MacOS/Spotify Helper" + net:                                                                                             false,
		"/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer) --type=renderer": false,
	}
	for args, want := range cases {
		if got := isBrowserNetworkProcess(args); got != want {
			t.Errorf("isBrowserNetworkProcess(%.60q…) = %v, want %v", args, got, want)
		}
	}
}

func TestApplyHostsRemovesLegacyAndDuplicateBlocks(t *testing.T) {
	p := filepath.Join(t.TempDir(), "hosts")
	orig := "127.0.0.1 localhost\n"
	legacy := "# >>> quartzo: não edite este bloco >>>\n0.0.0.0 youtube.com\n# <<< quartzo <<<\n"
	current := markerBegin + "\n0.0.0.0 x.com\n" + markerEnd + "\n"
	os.WriteFile(p, []byte(orig+legacy+"::1 localhost\n"+current), 0o644)

	if _, err := ApplyHosts(p, nil); err != nil {
		t.Fatal(err)
	}
	b, _ := os.ReadFile(p)
	if got, want := string(b), orig+"::1 localhost\n"; got != want {
		t.Fatalf("blocks not removed:\n%q\nwant\n%q", got, want)
	}
}

func TestParseProcsHandlesLongLines(t *testing.T) {
	long := "/Applications/" + strings.Repeat("x", 200_000) + ".app/Contents/MacOS/x"
	out := "  1 /sbin/launchd\n42 " + long + "\nnot-a-pid /bin/sh\n 7 /Applications/Slack.app/Contents/MacOS/Slack"
	procs := parseProcs(out)
	if len(procs) != 3 || procs[1].PID != 42 || procs[1].Path != long || procs[2].PID != 7 {
		t.Fatalf("unexpected procs: %d entries", len(procs))
	}
}
