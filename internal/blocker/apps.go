package blocker

import (
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
)

type Proc struct {
	PID  int
	Path string
}

func ListProcs() ([]Proc, error) {
	out, err := exec.Command("ps", "-axo", "pid=,comm=").Output()
	if err != nil {
		return nil, err
	}
	return parseProcs(string(out)), nil
}

func parseProcs(out string) []Proc {
	var procs []Proc
	for line := range strings.Lines(out) {
		line = strings.TrimSpace(line)
		pidStr, path, ok := strings.Cut(line, " ")
		if !ok {
			continue
		}
		pid, err := strconv.Atoi(pidStr)
		if err != nil {
			continue
		}
		procs = append(procs, Proc{PID: pid, Path: strings.TrimSpace(path)})
	}
	return procs
}

func MatchApp(path string, rules []string) (string, bool) {
	lower := strings.ToLower(path)
	base := strings.ToLower(filepath.Base(path))
	for _, r := range rules {
		lr := strings.TrimSuffix(strings.ToLower(r), "/")
		if strings.HasPrefix(lr, "/") {
			if strings.HasSuffix(lr, ".app") {
				if strings.HasPrefix(lower, lr+"/") && isAppProcess(lower[len(lr)+1:]) {
					return r, true
				}
			} else if strings.HasPrefix(lower, lr) {
				return r, true
			}
			continue
		}
		if base == lr && !strings.Contains(lower, ".app/") {
			return r, true
		}
		bundle := "/" + lr + ".app/"
		if i := strings.Index(lower, bundle); i >= 0 && isAppProcess(lower[i+len(bundle):]) {
			return r, true
		}
	}
	return "", false
}

func isAppProcess(inBundle string) bool {
	return strings.HasPrefix(inBundle, "contents/macos/") || strings.HasPrefix(inBundle, "contents/frameworks/")
}

type Killer struct {
	termed map[int]bool
}

func NewKiller() *Killer { return &Killer{termed: map[int]bool{}} }

func (k *Killer) Run(rules []string) ([]string, error) {
	if len(rules) == 0 {
		k.termed = map[int]bool{}
		return nil, nil
	}
	procs, err := ListProcs()
	if err != nil {
		return nil, err
	}
	self := os.Getpid()
	alive := map[int]bool{}
	hit := map[string]bool{}
	var hits []string
	for _, p := range procs {
		if p.PID <= 1 || p.PID == self {
			continue
		}
		rule, ok := MatchApp(p.Path, rules)
		if !ok {
			continue
		}
		sig := syscall.SIGTERM
		if k.termed[p.PID] {
			sig = syscall.SIGKILL
		}
		if syscall.Kill(p.PID, sig) == nil {
			alive[p.PID] = true
			if !hit[rule] {
				hit[rule] = true
				hits = append(hits, rule)
			}
		}
	}
	k.termed = alive
	return hits, nil
}
