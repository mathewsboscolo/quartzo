package blocker

import (
	"bufio"
	"bytes"
	"os/exec"
	"strconv"
	"strings"
	"syscall"
)

var chromiumBrowsers = []string{
	"/Google Chrome.app/", "/Google Chrome Beta.app/", "/Google Chrome Canary.app/", "/Chromium.app/",
	"/Dia.app/", "/Arc.app/", "/Brave Browser.app/", "/Microsoft Edge.app/", "/Vivaldi.app/",
	"/Opera.app/", "/Opera GX.app/", "/Comet.app/",
}

const chromiumNetworkService = "--utility-sub-type=network.mojom.NetworkService"

func isBrowserNetworkProcess(args string) bool {
	if !strings.Contains(args, chromiumNetworkService) {
		return false
	}
	for _, b := range chromiumBrowsers {
		if strings.Contains(args, b) {
			return true
		}
	}
	return false
}

func ResetBrowserConnections() []int {
	out, err := exec.Command("ps", "-axo", "pid=,args=").Output()
	if err != nil {
		return nil
	}
	var stopped []int
	sc := bufio.NewScanner(bytes.NewReader(out))
	sc.Buffer(make([]byte, 64*1024), 1024*1024)
	for sc.Scan() {
		pidStr, args, ok := strings.Cut(strings.TrimSpace(sc.Text()), " ")
		if !ok || !isBrowserNetworkProcess(args) {
			continue
		}
		if pid, err := strconv.Atoi(pidStr); err == nil && syscall.Kill(pid, syscall.SIGTERM) == nil {
			stopped = append(stopped, pid)
		}
	}
	return stopped
}
