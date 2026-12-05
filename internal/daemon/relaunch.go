package daemon

import (
	"fmt"
	"log"
	"os"
	"os/exec"
	"os/user"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/mathewsboscolo/quartzo/internal/blocker"
)

const (
	appBundleID     = "com.quartzo.app"
	appExecutable   = "/quartzo.app/contents/macos/quartzo"
	relaunchCheck   = 5 * time.Second
	relaunchBackoff = 15 * time.Second
)

type relauncher struct {
	lastCheck  time.Time
	lastLaunch time.Time
	failing    bool
}

func (r *relauncher) tick(now time.Time) {
	if now.Sub(r.lastCheck) < relaunchCheck || now.Sub(r.lastLaunch) < relaunchBackoff {
		return
	}
	r.lastCheck = now
	procs, err := blocker.ListProcs()
	if err != nil || appRunning(procs) {
		return
	}
	uid, name, ok := consoleUser()
	if !ok {
		return
	}
	r.lastLaunch = now
	out, err := exec.Command("launchctl", "asuser", strconv.Itoa(uid),
		"sudo", "-u", name, "/usr/bin/open", "-g", "-b", appBundleID).CombinedOutput()
	if err != nil {
		if !r.failing {
			log.Printf("could not reopen Quartzo.app: %v: %s", err, strings.TrimSpace(string(out)))
		}
		r.failing = true
		return
	}
	r.failing = false
	log.Printf("Quartzo.app was closed during a session, reopened it for %s", name)
}

func appRunning(procs []blocker.Proc) bool {
	for _, p := range procs {
		if strings.HasSuffix(strings.ToLower(p.Path), appExecutable) {
			return true
		}
	}
	return false
}

func consoleUser() (int, string, bool) {
	info, err := os.Stat("/dev/console")
	if err != nil {
		return 0, "", false
	}
	st, ok := info.Sys().(*syscall.Stat_t)
	if !ok || st.Uid == 0 {
		return 0, "", false
	}
	u, err := user.LookupId(fmt.Sprint(st.Uid))
	if err != nil {
		return 0, "", false
	}
	return int(st.Uid), u.Username, true
}
