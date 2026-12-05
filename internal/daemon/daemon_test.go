package daemon

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/mathewsboscolo/quartzo/internal/blocker"
	"github.com/mathewsboscolo/quartzo/internal/config"
	"github.com/mathewsboscolo/quartzo/internal/ipc"
)

func newTestDaemon(t *testing.T) *Daemon {
	t.Helper()
	dir := t.TempDir()
	d := &Daemon{
		opts:   Options{StateDir: dir, HostsPath: filepath.Join(dir, "hosts")},
		killer: blocker.NewKiller(),
		cfg:    config.Default(),
	}
	return d
}

func must(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}

func TestDeepModeCannotStopOrBreak(t *testing.T) {
	d := newTestDaemon(t)
	must(t, d.handle(ipc.Request{Cmd: "start", Minutes: 10, Mode: "deep"}))
	if err := d.handle(ipc.Request{Cmd: "stop"}); err == nil {
		t.Error("deep focus should not allow stopping")
	}
	if err := d.handle(ipc.Request{Cmd: "break"}); err == nil {
		t.Error("deep focus should not allow breaks")
	}
	if err := d.handle(ipc.Request{Cmd: "remove", Kind: "site", Value: "youtube.com"}); err == nil {
		t.Error("deep focus should not allow removing a site")
	}
	d2 := newTestDaemon(t)
	must(t, d2.handle(ipc.Request{Cmd: "start", Minutes: 10, Hard: true}))
	if d2.sess.Mode != config.ModeDeep {
		t.Errorf("hard=true should become deep, got %q", d2.sess.Mode)
	}
}

func TestWaitModeNeedsConfirmation(t *testing.T) {
	old := ipc.WaitDelay
	ipc.WaitDelay = 50 * time.Millisecond
	defer func() { ipc.WaitDelay = old }()

	d := newTestDaemon(t)
	must(t, d.handle(ipc.Request{Cmd: "start", Minutes: 10, Mode: "wait"}))

	must(t, d.handle(ipc.Request{Cmd: "stop"}))
	if !d.sess.Active || d.pending != "stop" {
		t.Fatal("the first stop should only arm the confirmation")
	}
	if err := d.handle(ipc.Request{Cmd: "stop"}); err == nil || !strings.Contains(err.Error(), "confirm") {
		t.Fatalf("stop before the wait should fail, got %v", err)
	}
	time.Sleep(60 * time.Millisecond)
	must(t, d.handle(ipc.Request{Cmd: "stop"}))
	if d.sess.Active {
		t.Fatal("a confirmed stop should end the session")
	}
	if len(d.history) != 1 || d.history[0].Completed {
		t.Fatalf("history should have 1 incomplete session: %+v", d.history)
	}
}

func TestBreakSuspendsBlocking(t *testing.T) {
	d := newTestDaemon(t)
	must(t, d.handle(ipc.Request{Cmd: "start", Minutes: 30}))
	must(t, d.handle(ipc.Request{Cmd: "break", Minutes: 5}))
	if !d.sess.onBreak(time.Now()) {
		t.Fatal("should be on a break")
	}
	if err := d.handle(ipc.Request{Cmd: "break"}); err == nil {
		t.Error("should not take two breaks at once")
	}
	must(t, d.handle(ipc.Request{Cmd: "resume"}))
	if d.sess.onBreak(time.Now()) || d.sess.BreakSecs > 1 {
		t.Fatalf("resume should end the break and give the time back: %+v", d.sess)
	}
}

func TestScheduleStartsOnceAndRespectsStop(t *testing.T) {
	d := newTestDaemon(t)
	sc := config.Schedule{Name: "Morning", Days: []int{0, 1, 2, 3, 4, 5, 6}, Start: "00:00", End: "23:59", Enabled: true}
	must(t, d.handle(ipc.Request{Cmd: "schedule_save", Schedule: &sc}))

	now := time.Now()
	if now.Hour() == 23 && now.Minute() == 59 {
		t.Skip("outside the test window")
	}
	d.startScheduled(now)
	if !d.sess.Active || d.sess.Name != "Morning" || d.sess.ScheduleID == "" {
		t.Fatalf("schedule should have started: %+v", d.sess)
	}
	must(t, d.handle(ipc.Request{Cmd: "stop"}))
	d.startScheduled(now)
	if d.sess.Active {
		t.Fatal("after stopping, the same window should not reopen")
	}

	id := d.cfg.Schedules[0].ID
	must(t, d.handle(ipc.Request{Cmd: "schedule_toggle", Value: id}))
	if d.cfg.Schedules[0].Enabled {
		t.Error("toggle should disable it")
	}
	must(t, d.handle(ipc.Request{Cmd: "schedule_remove", Value: id}))
	if len(d.cfg.Schedules) != 0 {
		t.Error("remove should delete it")
	}
}

func TestCorruptSessionIsRestoredFromBackup(t *testing.T) {
	d := newTestDaemon(t)
	must(t, d.handle(ipc.Request{Cmd: "start", Minutes: 30, Mode: "deep", Name: "Thesis"}))
	path := d.sessionPath()
	must(t, os.WriteFile(path, []byte(`{"active": tru`), 0o644))

	sess, ok := loadState[session](path)
	if !ok || !sess.Active || sess.Mode != config.ModeDeep || sess.Name != "Thesis" {
		t.Fatalf("deep session should come back from the backup, got %+v ok=%v", sess, ok)
	}
	kept, _ := filepath.Glob(path + ".corrupt-*")
	if len(kept) != 1 {
		t.Errorf("the corrupt file should be kept aside, found %v", kept)
	}
}

func TestCorruptSessionWithoutBackupStartsEmpty(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "session.json")
	must(t, os.WriteFile(path, []byte("garbage"), 0o644))
	must(t, os.WriteFile(backupPath(path), []byte("garbage"), 0o644))

	sess, ok := loadState[session](path)
	if ok || sess.Active {
		t.Errorf("expected an empty session, got %+v ok=%v", sess, ok)
	}
	kept, _ := filepath.Glob(filepath.Join(dir, "*.corrupt-*"))
	if len(kept) != 2 {
		t.Errorf("both unreadable files should be kept aside, found %v", kept)
	}
}

func TestRemainingIsNeverNegative(t *testing.T) {
	now := time.Now()
	s := session{Active: true, EndsAt: now.Add(-time.Minute)}
	if r := s.remaining(now); r != 0 {
		t.Errorf("remaining after the end = %v, want 0", r)
	}
	if r := (session{EndsAt: now.Add(time.Hour)}).remaining(now); r != 0 {
		t.Errorf("remaining of an inactive session = %v, want 0", r)
	}
}

func TestAppRunningMatchesOnlyTheAppExecutable(t *testing.T) {
	cases := map[string]bool{
		"/Applications/Quartzo.app/Contents/MacOS/Quartzo":               true,
		"/Users/me/Dev/quartzo/build/Quartzo.app/Contents/MacOS/Quartzo": true,
		"/Applications/Quartzo.app/Contents/Helpers/quartzo":             false,
		"/Library/PrivilegedHelperTools/com.quartzo.daemon":              false,
		"/Applications/Quartzo Helper.app/Contents/MacOS/Quartzo Helper": false,
	}
	for path, want := range cases {
		if got := appRunning([]blocker.Proc{{PID: 10, Path: path}}); got != want {
			t.Errorf("appRunning(%q) = %v, want %v", path, got, want)
		}
	}
}

func TestStartUntilAndRemoteStop(t *testing.T) {
	d := newTestDaemon(t)
	until := time.Now().Add(42 * time.Minute).Truncate(time.Second)
	must(t, d.handle(ipc.Request{Cmd: "start", Mode: "wait", Until: until}))
	if !d.sess.EndsAt.Equal(until) {
		t.Fatalf("EndsAt = %v, want %v", d.sess.EndsAt, until)
	}
	must(t, d.handle(ipc.Request{Cmd: "stop", Remote: true}))
	if d.sess.Active {
		t.Error("a remote stop should end a wait-mode session without the local wait")
	}

	must(t, d.handle(ipc.Request{Cmd: "start", Mode: "deep", Minutes: 10}))
	if err := d.handle(ipc.Request{Cmd: "stop", Remote: true}); err == nil || !d.sess.Active {
		t.Error("a remote stop must not end deep focus")
	}
	if err := (newTestDaemon(t)).handle(ipc.Request{Cmd: "start", Until: time.Now().Add(-time.Minute)}); err == nil {
		t.Error("an end time in the past should be rejected")
	}
}
