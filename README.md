# ◆ Quartzo

An **open source** distraction blocker for macOS — a free alternative to
Opal: a native SwiftUI app on top of a small Go daemon. Start a focus
session (or let a schedule start it for you) and Quartzo blocks distracting
sites and closes distracting apps until the time is up.

- **Three difficulty levels**: *normal* (pause and stop whenever you want),
  *wait* (to pause or stop, wait 15 s and confirm) and *deep* (no breaks, no
  giving up, no removing blocks).
- **Breaks** of 5 minutes in the middle of a session, which don't count as
  focus time.
- **Schedules**: recurring sessions, e.g. Mon–Fri from 9am to 12pm.
- **Block screens**: opened a blocked app? You get a screen showing how much
  time is left instead of the app. Tabs on blocked sites in Safari, Chrome,
  Dia, Arc, Brave, Edge and Vivaldi switch to a block page instead of a
  "no internet" error (macOS asks once per browser to let Quartzo control
  it).
- **Stats**: focus time today and this week, day streak, completed sessions
  and blocked attempts. Everything stays on your Mac.

## How it works

```
┌──────────────────────┐   Unix socket   ┌─────────────────────────┐
│ Quartzo.app (SwiftUI)│ ──────────────▶ │ daemon (Go, root,       │
│  window + menu bar   │ JSON per line   │ launchd)                │
│  block screens       │                 │  • /etc/hosts → sites   │
└──────────────────────┘                 │  • terminates apps      │
                                         │  • checks every 1s      │
                                         └─────────────────────────┘
```

- `cmd/`, `internal/`: the Go daemon. No dependencies, no cgo.
- `macos/`: the SwiftUI app (window, menu bar, block screens). It talks to
  the daemon over its socket, and every rule (wait mode, deep focus) is
  enforced by the daemon, not the UI.

- **Sites**: the daemon writes a marked block into `/etc/hosts` pointing the
  domains to `0.0.0.0` and flushes the DNS cache. If someone edits the file
  during a session, the block comes back within 1 second.
- **Apps**: every second, processes of blocked apps get `SIGTERM` (and
  `SIGKILL` if they insist). `Slack` matches everything inside `Slack.app`.
- **Wait mode**: the first request to pause or stop only arms the action; it
  only happens if confirmed after 15 s. The daemon enforces this, so it
  applies to the window and the menu bar alike.
- **Staying open**: Quartzo.app refuses to quit during a session (shutting
  down or logging out still works), and if it is force quit, the daemon
  opens it again within seconds.
- **Deep focus**: you cannot stop, pause, remove blocks, change the running
  schedule or uninstall until the time is up. The session is saved to disk,
  so rebooting the Mac or killing the daemon doesn't help.
- **Schedules**: every second the daemon checks whether a scheduled window is
  open and starts the session. If you stop a scheduled session, that window
  won't reopen.

## Installation

1. Download `Quartzo-<version>.dmg` from the
   [latest release](../../releases/latest) and drag Quartzo to Applications.
2. Open Quartzo. The first time, it offers to install its background service
   (asks for your admin password once).
3. Optional: turn on "Open at login" in the menu bar popover.

Releases are not notarized yet, so the first time macOS may refuse to open
the app: right-click it and choose Open, or run
`xattr -dr com.apple.quarantine /Applications/Quartzo.app`.

When you update the app, it notices the service is from an older version and
offers to update it. To remove everything, use "Uninstall service…" in the
menu bar popover and delete the app.

Files: config, session and history in `/Library/Application Support/Quartzo/`,
log in `/var/log/quartzo.log`, the service at
`/Library/PrivilegedHelperTools/com.quartzo.daemon`.

### Building from source

Requires macOS 14+, Go and the Xcode Command Line Tools (Xcode itself is not
needed).

```sh
make install-app            # builds Quartzo.app, copies it to /Applications and opens it
make dmg VERSION=1.2.3      # universal app in build/Quartzo-1.2.3.dmg
```

Without `VERSION`, builds are versioned `dev-<commit>`, plus a timestamp when
the tree has uncommitted changes, so the app offers to update the service
after every local change. Numbered versions are left to releases.

### Releases

Every push to `main` runs the tests, builds a universal `.dmg` and publishes
it as release `v0.2.<run number>` (`.github/workflows/release.yml`). Pull
requests just run the tests and build the app.

To ship signed and notarized builds, add these repository secrets and the
workflow does the rest: `MACOS_CERT_P12` (base64 of a Developer ID
Application `.p12`), `MACOS_CERT_PASSWORD`, `APPLE_ID`, `APPLE_TEAM_ID` and
`APPLE_APP_PASSWORD` (an app-specific password).

## Development

You can run the daemon without root, pointing it at test files, and point
a debug build of the app at it with `QUARTZO_SOCKET`:

```sh
go run ./cmd/quartzo daemon --socket /tmp/qz.sock --state-dir /tmp/qz --hosts /tmp/qz-hosts --no-flush --relaunch-app=false
CONFIG=debug make app
QUARTZO_SOCKET=/tmp/qz.sock build/Quartzo.app/Contents/MacOS/Quartzo
```

`QUARTZO_SNAPSHOT=<dir>` renders every screen to PNG files in `<dir>` and
quits, handy for checking the UI without screen recording access.

The app is built with plain `swiftc` (`macos/scripts/build-app.sh`), so it
works with just the Command Line Tools. `macos/Package.swift` is there for
opening the project in Xcode.

## Known limitations

- Browsers reuse connections they already have open, so blocking a site in
  /etc/hosts does nothing for a tab that was already on it. When blocking
  starts, the daemon restarts the network process of Chromium browsers
  (Chrome, Dia, Arc, Brave, Edge…), which drops those connections while
  keeping the tabs open. Safari is not covered yet: reload or close the tab.
- Browsers with **secure DNS (DoH)** may ignore the hosts file. Turn it off
  if a site still opens.
- `/etc/hosts` doesn't support wildcards; we block the domain, the `www.`,
  `m.`, `mobile.` and `web.` prefixes, and, for popular sites, the API and
  CDN domains they load content from (`internal/blocker/hosts.go`). Without
  those, web apps that cache their pages in a service worker (like x.com)
  still open.
- Anyone with an admin password can get around it (e.g. `launchctl bootout`).
  The goal is friction, not absolute security.

## License

MIT
