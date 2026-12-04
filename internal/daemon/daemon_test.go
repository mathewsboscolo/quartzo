package daemon

import (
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
