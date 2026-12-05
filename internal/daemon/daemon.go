package daemon

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"net"
	"os"
	"os/signal"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/mathewsboscolo/quartzo/internal/blocker"
	"github.com/mathewsboscolo/quartzo/internal/config"
	"github.com/mathewsboscolo/quartzo/internal/ipc"
	"github.com/mathewsboscolo/quartzo/internal/version"
)

const DefaultStateDir = "/Library/Application Support/Quartzo"

type Options struct {
	SocketPath    string
	StateDir      string
	HostsPath     string
	FlushDNS      bool
	ResetBrowsers bool
	RelaunchApp   bool
	Tick          time.Duration
}

type session struct {
	Active      bool      `json:"active"`
	Mode        string    `json:"mode,omitempty"`
	Hard        bool      `json:"hard,omitempty"`
	Name        string    `json:"name,omitempty"`
	ScheduleID  string    `json:"schedule_id,omitempty"`
	ScheduleKey string    `json:"schedule_key,omitempty"`
	StartedAt   time.Time `json:"started_at,omitzero"`
	EndsAt      time.Time `json:"ends_at,omitzero"`
	BreakUntil  time.Time `json:"break_until,omitzero"`
	BreakSecs   int       `json:"break_secs,omitempty"`
	Blocks      int       `json:"blocks,omitempty"`
}

func (s session) onBreak(now time.Time) bool { return s.Active && now.Before(s.BreakUntil) }

func (s session) remaining(now time.Time) time.Duration {
	if !s.Active {
		return 0
	}
	return max(s.EndsAt.Sub(now), 0).Round(time.Second)
}

type historyEntry struct {
	ipc.Entry
	ScheduleKey string `json:"schedule_key,omitempty"`
}

const maxHistory = 5000

type Daemon struct {
	opts   Options
	killer *blocker.Killer

	mu            sync.Mutex
	cfg           config.Config
	sess          session
	history       []historyEntry
	lastBlocked   string
	lastBlockedAt time.Time
	blockSeq      uint64
	browsersReset bool
	lastProcErr   string
	relaunch      relauncher

	pending        string
	pendingAt      time.Time
	pendingMinutes int
}

func (d *Daemon) configPath() string  { return filepath.Join(d.opts.StateDir, "config.json") }
func (d *Daemon) sessionPath() string { return filepath.Join(d.opts.StateDir, "session.json") }
func (d *Daemon) historyPath() string { return filepath.Join(d.opts.StateDir, "history.json") }

func Run(opts Options) error {
	if opts.Tick <= 0 {
		opts.Tick = time.Second
	}
	d := &Daemon{opts: opts, killer: blocker.NewKiller()}

	cfg, err := config.Load(d.configPath())
	if err != nil {
		log.Printf("config: %v", err)
	}
	d.cfg = cfg
	d.sess, _ = loadState[session](d.sessionPath())
	if d.sess.Active && d.sess.Mode == "" {
		d.sess.Mode = config.ModeNormal
		if d.sess.Hard {
			d.sess.Mode = config.ModeDeep
		}
	}
	d.history, _ = loadState[[]historyEntry](d.historyPath())

	_ = os.Remove(opts.SocketPath)
	ln, err := net.Listen("unix", opts.SocketPath)
	if err != nil {
		return fmt.Errorf("opening socket: %w", err)
	}
	if err := os.Chmod(opts.SocketPath, 0o666); err != nil {
		return err
	}
	go d.serve(ln)

	sigs := make(chan os.Signal, 1)
	signal.Notify(sigs, syscall.SIGINT, syscall.SIGTERM)
	ticker := time.NewTicker(opts.Tick)
	defer ticker.Stop()

	log.Printf("quartzo daemon running (socket %s)", opts.SocketPath)
	d.enforce()
	for {
		select {
		case <-ticker.C:
			d.enforce()
		case sig := <-sigs:
			log.Printf("received %s, exiting", sig)
			ln.Close()
			d.mu.Lock()
			active := d.sess.Active
			d.mu.Unlock()
			if !active {
				d.applyHosts(nil)
			}
			return nil
		}
	}
}

func (d *Daemon) enforce() {
	d.mu.Lock()
	defer d.mu.Unlock()
	now := time.Now()

	if d.sess.Active && !now.Before(d.sess.EndsAt) {
		log.Printf("session ended")
		d.endSession(true, d.sess.EndsAt)
	}
	if !d.sess.Active {
		d.startScheduled(now)
	}
	if d.pending != "" && now.After(d.pendingAt.Add(ipc.WaitDelay+ipc.ConfirmWindow)) {
		d.pending = ""
	}

	var sites, apps []string
	if d.sess.Active && !d.sess.onBreak(now) {
		sites, apps = d.cfg.Sites, d.cfg.Apps
	}
	d.applyHosts(sites)
	if d.sess.Active && d.opts.RelaunchApp {
		d.relaunch.tick(now)
	}
	hits, err := d.killer.Run(apps)
	if msg := errString(err); msg != d.lastProcErr {
		d.lastProcErr = msg
		if err != nil {
			log.Printf("listing processes: %v", err)
		}
	}
	if len(hits) > 0 {
		log.Printf("blocked apps: %v", hits)
		d.lastBlocked = hits[len(hits)-1]
		d.lastBlockedAt = now
		d.blockSeq += uint64(len(hits))
		d.sess.Blocks += len(hits)
		d.saveSession()
	}
}

func errString(err error) string {
	if err == nil {
		return ""
	}
	return err.Error()
}

func (d *Daemon) startScheduled(now time.Time) {
	for _, sc := range d.cfg.Schedules {
		if !sc.Enabled {
			continue
		}
		st, en, ok := sc.Window(now)
		if !ok {
			continue
		}
		key := fmt.Sprintf("%s@%d", sc.ID, st.Unix())
		if d.windowUsed(key) {
			continue
		}
		d.sess = session{
			Active:      true,
			Mode:        sc.Mode,
			Name:        sc.Name,
			ScheduleID:  sc.ID,
			ScheduleKey: key,
			StartedAt:   now,
			EndsAt:      en,
		}
		d.pending = ""
		d.saveSession()
		log.Printf("schedule %q started (until %s)", sc.Name, en.Format("15:04"))
		return
	}
}

func (d *Daemon) windowUsed(key string) bool {
	for i := len(d.history) - 1; i >= 0 && i >= len(d.history)-50; i-- {
		if d.history[i].ScheduleKey == key {
			return true
		}
	}
	return false
}

func (d *Daemon) endSession(completed bool, at time.Time) {
	s := d.sess
	breakSecs := s.BreakSecs
	if at.Before(s.BreakUntil) {
		breakSecs -= int(s.BreakUntil.Sub(at).Seconds())
	}
	d.history = append(d.history, historyEntry{
		Entry: ipc.Entry{
			Name:       s.Name,
			Mode:       s.Mode,
			ScheduleID: s.ScheduleID,
			StartedAt:  s.StartedAt,
			EndedAt:    at,
			PlannedEnd: s.EndsAt,
			BreakSecs:  max(breakSecs, 0),
			Completed:  completed,
			Blocks:     s.Blocks,
		},
		ScheduleKey: s.ScheduleKey,
	})
	if len(d.history) > maxHistory {
		d.history = slices.Clone(d.history[len(d.history)-maxHistory:])
	}
	if err := saveState(d.historyPath(), d.history); err != nil {
		log.Printf("error saving history: %v", err)
	}
	d.sess = session{}
	d.pending = ""
	d.saveSession()
}

func (d *Daemon) applyHosts(sites []string) {
	changed, err := blocker.ApplyHosts(d.opts.HostsPath, sites)
	if err != nil {
		log.Printf("hosts error: %v", err)
		return
	}
	if changed {
		log.Printf("hosts updated (%d sites)", len(sites))
		if d.opts.FlushDNS {
			blocker.FlushDNS()
		}
	}
	if len(sites) == 0 {
		d.browsersReset = false
	} else if (changed || !d.browsersReset) && d.opts.ResetBrowsers {
		d.browsersReset = true
		if pids := blocker.ResetBrowserConnections(); len(pids) > 0 {
			log.Printf("reset browser network processes: %v", pids)
		}
	}
}

func (d *Daemon) saveSession() {
	if err := saveState(d.sessionPath(), d.sess); err != nil {
		log.Printf("error saving session: %v", err)
	}
}

func backupPath(path string) string { return path + ".bak" }

func saveState(path string, v any) error {
	b, err := json.Marshal(v)
	if err != nil {
		return err
	}
	if err := config.WriteFileAtomic(path, b, 0o644); err != nil {
		return err
	}
	return config.WriteFileAtomic(backupPath(path), b, 0o644)
}

func loadState[T any](path string) (T, bool) {
	v, err := readJSON[T](path)
	if err == nil {
		return v, true
	}
	if !errors.Is(err, os.ErrNotExist) {
		log.Printf("%s is unreadable: %v", path, err)
		preserve(path)
	}
	bak, berr := readJSON[T](backupPath(path))
	if berr == nil {
		log.Printf("restored %s from its backup", path)
		return bak, true
	}
	if !errors.Is(berr, os.ErrNotExist) {
		log.Printf("%s is unreadable: %v", backupPath(path), berr)
		preserve(backupPath(path))
	}
	if !errors.Is(err, os.ErrNotExist) {
		log.Printf("no usable copy of %s, starting empty", path)
	}
	var zero T
	return zero, false
}

func readJSON[T any](path string) (T, error) {
	var v T
	b, err := os.ReadFile(path)
	if err != nil {
		return v, err
	}
	if err := json.Unmarshal(b, &v); err != nil {
		var zero T
		return zero, err
	}
	return v, nil
}

func preserve(path string) {
	dst := fmt.Sprintf("%s.corrupt-%s", path, time.Now().Format("20060102-150405"))
	if err := os.Rename(path, dst); err != nil {
		log.Printf("could not keep a copy of %s: %v", path, err)
		return
	}
	log.Printf("kept the unreadable file as %s", dst)
}

func (d *Daemon) serve(ln net.Listener) {
	for {
		conn, err := ln.Accept()
		if err != nil {
			if errors.Is(err, net.ErrClosed) {
				return
			}
			continue
		}
		go d.handleConn(conn)
	}
}

func (d *Daemon) handleConn(conn net.Conn) {
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(5 * time.Second))
	line, err := bufio.NewReader(conn).ReadBytes('\n')
	if err != nil {
		return
	}
	var req ipc.Request
	resp := ipc.Response{OK: true}
	if err := json.Unmarshal(line, &req); err != nil {
		resp = ipc.Response{Error: "invalid request"}
	} else if err := d.handle(req); err != nil {
		resp = ipc.Response{Error: err.Error()}
	}
	st := d.status(req.Cmd == "history")
	resp.Status = &st
	_ = json.NewEncoder(conn).Encode(resp)

	if req.Cmd != "status" {
		d.enforce()
	}
}

func (d *Daemon) status(withHistory bool) ipc.Status {
	d.mu.Lock()
	defer d.mu.Unlock()
	st := ipc.Status{
		Version:       version.Version,
		Active:        d.sess.Active,
		Mode:          d.sess.Mode,
		Hard:          d.sess.Active && d.sess.Mode == config.ModeDeep,
		Name:          d.sess.Name,
		ScheduleID:    d.sess.ScheduleID,
		StartedAt:     d.sess.StartedAt,
		EndsAt:        d.sess.EndsAt,
		BreakUntil:    d.sess.BreakUntil,
		Blocks:        d.sess.Blocks,
		Sites:         slices.Clone(d.cfg.Sites),
		Apps:          slices.Clone(d.cfg.Apps),
		Schedules:     slices.Clone(d.cfg.Schedules),
		LastBlocked:   d.lastBlocked,
		LastBlockedAt: d.lastBlockedAt,
		BlockSeq:      d.blockSeq,
	}
	if d.pending != "" {
		st.Pending = d.pending
		st.PendingReadyAt = d.pendingAt.Add(ipc.WaitDelay)
		st.PendingUntil = st.PendingReadyAt.Add(ipc.ConfirmWindow)
	}
	if withHistory {
		st.History = make([]ipc.Entry, len(d.history))
		for i, h := range d.history {
			st.History[i] = h.Entry
		}
	}
	return st
}

func (d *Daemon) confirm(action string, minutes int) (bool, error) {
	now := time.Now()
	if d.pending == action {
		ready := d.pendingAt.Add(ipc.WaitDelay)
		if now.Before(ready) {
			return false, fmt.Errorf("take a breath: you can confirm in %ds", int(ready.Sub(now).Seconds())+1)
		}
		if now.Before(ready.Add(ipc.ConfirmWindow)) {
			d.pending = ""
			return true, nil
		}
	}
	d.pending, d.pendingAt, d.pendingMinutes = action, now, minutes
	return false, nil
}

func (d *Daemon) handle(req ipc.Request) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	now := time.Now()

	switch req.Cmd {
	case "status", "history":
		return nil

	case "start":
		if d.sess.Active {
			return fmt.Errorf("a session is already active (%s left)", d.sess.remaining(now))
		}
		endsAt := now.Add(time.Duration(req.Minutes) * time.Minute)
		if !req.Until.IsZero() {
			endsAt = req.Until
		}
		if d := endsAt.Sub(now); d < 30*time.Second || d > 24*time.Hour {
			return errors.New("duration must be between 1 minute and 24 hours")
		}
		mode, err := config.NormalizeMode(req.Mode)
		if err != nil {
			return err
		}
		if req.Hard {
			mode = config.ModeDeep
		}
		d.sess = session{
			Active:    true,
			Mode:      mode,
			Name:      strings.TrimSpace(req.Name),
			StartedAt: now,
			EndsAt:    endsAt,
		}
		d.pending = ""
		d.saveSession()
		log.Printf("session started until %s, mode %s", endsAt.Format("15:04:05"), mode)
		return nil

	case "stop":
		if !d.sess.Active {
			return errors.New("no active session")
		}
		switch d.sess.Mode {
		case config.ModeDeep:
			return fmt.Errorf("deep focus: you cannot stop now, %s left", d.sess.remaining(now))
		case config.ModeWait:
			if req.Remote {
				break
			}
			if ok, err := d.confirm("stop", 0); !ok {
				return err
			}
		}
		d.endSession(false, now)
		log.Printf("session stopped by the user")
		return nil

	case "break":
		if !d.sess.Active {
			return errors.New("no active session")
		}
		if d.sess.Mode == config.ModeDeep {
			return errors.New("deep focus: no breaks until the end")
		}
		if d.sess.onBreak(now) {
			return errors.New("you are already on a break")
		}
		minutes := req.Minutes
		if minutes == 0 {
			minutes = 5
		}
		if minutes < 1 || minutes > 30 {
			return errors.New("a break must be between 1 and 30 minutes")
		}
		if d.sess.Mode == config.ModeWait {
			if d.pending == "break" {
				minutes = d.pendingMinutes
			}
			if ok, err := d.confirm("break", minutes); !ok {
				return err
			}
		}
		d.sess.BreakUntil = now.Add(time.Duration(minutes) * time.Minute)
		d.sess.BreakSecs += minutes * 60
		d.saveSession()
		log.Printf("break of %d min", minutes)
		return nil

	case "resume":
		if !d.sess.onBreak(now) {
			return errors.New("you are not on a break")
		}
		d.sess.BreakSecs -= int(d.sess.BreakUntil.Sub(now).Seconds())
		d.sess.BreakUntil = time.Time{}
		d.saveSession()
		return nil

	case "cancel":
		d.pending = ""
		return nil

	case "add", "remove":
		return d.editList(req)

	case "schedule_save", "schedule_remove", "schedule_toggle":
		return d.editSchedules(req)
	}
	return fmt.Errorf("unknown command: %q", req.Cmd)
}

func (d *Daemon) editSchedules(req ipc.Request) error {
	deepRunning := func(id string) bool {
		return d.sess.Active && d.sess.Mode == config.ModeDeep && d.sess.ScheduleID == id
	}
	switch req.Cmd {
	case "schedule_save":
		if req.Schedule == nil {
			return errors.New("empty schedule")
		}
		sc := *req.Schedule
		if err := sc.Validate(); err != nil {
			return err
		}
		i := slices.IndexFunc(d.cfg.Schedules, func(x config.Schedule) bool { return x.ID == sc.ID })
		if i >= 0 {
			if deepRunning(sc.ID) {
				return errors.New("deep focus: this schedule is running, edit it later")
			}
			d.cfg.Schedules[i] = sc
		} else {
			d.cfg.Schedules = append(d.cfg.Schedules, sc)
		}
	default:
		i := slices.IndexFunc(d.cfg.Schedules, func(x config.Schedule) bool { return x.ID == req.Value })
		if i < 0 {
			return errors.New("schedule not found")
		}
		if deepRunning(req.Value) {
			return errors.New("deep focus: this schedule is running, change it later")
		}
		if req.Cmd == "schedule_remove" {
			d.cfg.Schedules = slices.Delete(d.cfg.Schedules, i, i+1)
		} else {
			d.cfg.Schedules[i].Enabled = !d.cfg.Schedules[i].Enabled
		}
	}
	return config.Save(d.configPath(), d.cfg)
}

func (d *Daemon) editList(req ipc.Request) error {
	if req.Cmd == "remove" && d.sess.Active && d.sess.Mode == config.ModeDeep {
		return errors.New("deep focus: you cannot remove blocks during the session")
	}
	var list *[]string
	var value string
	var err error
	switch req.Kind {
	case "site":
		list = &d.cfg.Sites
		value, err = config.NormalizeSite(req.Value)
	case "app":
		list = &d.cfg.Apps
		value, err = config.NormalizeApp(req.Value)
	default:
		return errors.New(`kind must be "site" or "app"`)
	}
	if err != nil {
		return err
	}
	if req.Cmd == "add" {
		*list = config.Add(*list, value)
	} else {
		var ok bool
		if *list, ok = config.Remove(*list, value); !ok {
			return fmt.Errorf("%q is not in the list", value)
		}
	}
	return config.Save(d.configPath(), d.cfg)
}
