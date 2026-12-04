package blocker

import (
	"bufio"
	"bytes"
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
	var procs []Proc
	sc := bufio.NewScanner(bytes.NewReader(out))
	for sc.Scan() {
		line := strings.TrimSpace(sc.Text())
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
	return procs, sc.Err()
}

func MatchApp(path string, rules []string) (string, bool) {
	lower := strings.ToLower(path)
	base := strings.ToLower(filepath.Base(path))
	for _, r := range rules {
		lr := strings.ToLower(r)
		if strings.HasPrefix(lr, "/") {
			if strings.HasPrefix(lower, lr) {
				return r, true
			}
			continue
		}
		if strings.Contains(lower, "/"+lr+".app/") || base == lr {
			return r, true
		}
	}
	return "", false
}

type Killer struct {
	termed map[int]bool
}

func NewKiller() *Killer { return &Killer{termed: map[int]bool{}} }

func (k *Killer) Run(rules []string) []string {
	if len(rules) == 0 {
		k.termed = map[int]bool{}
		return nil
	}
	procs, err := ListProcs()
	if err != nil {
		return nil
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
	return hits
}
