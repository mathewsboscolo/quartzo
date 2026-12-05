package main

import (
	"flag"
	"fmt"
	"os"

	"github.com/mathewsboscolo/quartzo/internal/daemon"
	"github.com/mathewsboscolo/quartzo/internal/install"
	"github.com/mathewsboscolo/quartzo/internal/ipc"
	"github.com/mathewsboscolo/quartzo/internal/version"
)

const usage = `Quartzo background service. Use Quartzo.app to control it.

  daemon      run the service (launchd does this)
  install     install and start the service (root)
  uninstall   stop and remove the service (root)
  version     print the version
`

func main() {
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, "error:", err)
		os.Exit(1)
	}
}

func run(args []string) error {
	if len(args) == 0 {
		fmt.Print(usage)
		return nil
	}
	switch args[0] {
	case "daemon":
		return runDaemon(args[1:])
	case "install":
		return install.Install()
	case "uninstall":
		return install.Uninstall()
	case "version", "--version", "-v":
		fmt.Println("quartzo", version.Version)
		return nil
	case "help", "-h", "--help":
		fmt.Print(usage)
		return nil
	}
	return fmt.Errorf("unknown command %q", args[0])
}

func runDaemon(args []string) error {
	fs := flag.NewFlagSet("daemon", flag.ExitOnError)
	socket := fs.String("socket", ipc.SocketPath(), "Unix socket path")
	stateDir := fs.String("state-dir", daemon.DefaultStateDir, "where to store config and session")
	hosts := fs.String("hosts", "/etc/hosts", "hosts file to manage")
	noFlush := fs.Bool("no-flush", false, "do not flush the DNS cache or reset browser connections")
	relaunch := fs.Bool("relaunch-app", true, "reopen Quartzo.app if it is closed during a session")
	_ = fs.Parse(args)
	return daemon.Run(daemon.Options{
		SocketPath:    *socket,
		StateDir:      *stateDir,
		HostsPath:     *hosts,
		FlushDNS:      !*noFlush,
		ResetBrowsers: !*noFlush,
		RelaunchApp:   *relaunch,
	})
}
