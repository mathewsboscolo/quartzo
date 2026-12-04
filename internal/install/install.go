package install

import (
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"

	"github.com/mathewsboscolo/quartzo/internal/blocker"
	"github.com/mathewsboscolo/quartzo/internal/config"
	"github.com/mathewsboscolo/quartzo/internal/daemon"
	"github.com/mathewsboscolo/quartzo/internal/ipc"
)

const (
	Label     = "com.quartzo.daemon"
	PlistPath = "/Library/LaunchDaemons/" + Label + ".plist"
	BinPath   = "/Library/PrivilegedHelperTools/" + Label
	LogPath   = "/var/log/quartzo.log"

	legacyBinPath = "/usr/local/bin/quartzo"
)

const plist = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>%s</string>
	<key>ProgramArguments</key>
	<array>
		<string>%s</string>
		<string>daemon</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
	<key>StandardOutPath</key>
	<string>%s</string>
	<key>StandardErrorPath</key>
	<string>%s</string>
</dict>
</plist>
`

func requireRoot() error {
	if os.Geteuid() != 0 {
		return errors.New("root required: run with sudo")
	}
	return nil
}

func Install() error {
	if err := requireRoot(); err != nil {
		return err
	}
	self, err := os.Executable()
	if err != nil {
		return err
	}
	if self, err = filepath.EvalSymlinks(self); err != nil {
		return err
	}
	if self != BinPath {
		if err := copyFile(self, BinPath); err != nil {
			return fmt.Errorf("copying binary: %w", err)
		}
	}
	content := fmt.Sprintf(plist, Label, BinPath, LogPath, LogPath)
	if err := config.WriteFileAtomic(PlistPath, []byte(content), 0o644); err != nil {
		return err
	}
	_ = exec.Command("launchctl", "bootout", "system/"+Label).Run()
	if out, err := exec.Command("launchctl", "bootstrap", "system", PlistPath).CombinedOutput(); err != nil {
		return fmt.Errorf("launchctl bootstrap: %v: %s", err, out)
	}
	_ = os.Remove(legacyBinPath)
	fmt.Println("✓ Quartzo installed. The service is running in the background.")
	return nil
}

func Uninstall() error {
	if err := requireRoot(); err != nil {
		return err
	}
	if st, err := ipc.Call(ipc.Request{Cmd: "status"}); err == nil && st.Active && st.Hard {
		return fmt.Errorf("deep focus is active: you can only uninstall after the session ends (%s left)",
			st.Remaining().Round(1e9))
	}
	_ = exec.Command("launchctl", "bootout", "system/"+Label).Run()
	if _, err := blocker.ApplyHosts("/etc/hosts", nil); err != nil {
		return fmt.Errorf("cleaning /etc/hosts: %w", err)
	}
	blocker.FlushDNS()
	for _, p := range []string{PlistPath, BinPath, legacyBinPath, ipc.DefaultSocket} {
		_ = os.Remove(p)
	}
	_ = os.RemoveAll(daemon.DefaultStateDir)
	fmt.Println("✓ Quartzo removed.")
	return nil
}

func copyFile(src, dst string) error {
	if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
		return err
	}
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	tmp := dst + ".new"
	out, err := os.OpenFile(tmp, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o755)
	if err != nil {
		return err
	}
	if _, err := io.Copy(out, in); err != nil {
		out.Close()
		return err
	}
	if err := out.Close(); err != nil {
		return err
	}
	return os.Rename(tmp, dst)
}
