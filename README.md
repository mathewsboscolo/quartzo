# ◆ Quartzo

An **open source** distraction blocker for macOS and iPhone — a free
alternative to Opal: a native SwiftUI app on top of a small Go daemon, plus
an iPhone app built on Apple's Screen Time APIs. Start a focus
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
  and blocked attempts. Everything stays on your devices.
- **iPhone + sync**: block sites and apps on the iPhone too. Your block list,
  schedules and running session sync with the Mac through your own iCloud.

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
- `ios/`: the iPhone app and its Screen Time extensions.
- `shared/QuartzoKit/`: sync models and the CloudKit client, compiled into
  both apps.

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

## iPhone

The iPhone app uses Apple's Screen Time APIs (FamilyControls,
ManagedSettings, DeviceActivity):

- **Sites** from the block list are blocked in every browser (up to 50).
- **Apps and categories** are picked with Apple's picker. iOS only hands the
  app opaque tokens, so app picks stay on the phone and don't sync.
- **Block screens**: opening a blocked app shows a Quartzo shield with the
  time it frees up.
- **Modes, breaks and schedules** work like on the Mac. In deep mode the
  Quartzo app can't be deleted until the session ends.
- Sessions end on time even when the app is closed: a DeviceActivity monitor
  extension lifts the shields.

### Sync

Both apps keep two records in the private CloudKit database of your iCloud
account (container `iCloud.com.quartzo`): the config (sites, schedules) and
the running manual session. The newest change wins. Starting a session on
one device starts it on the other with the same end time; stopping a normal
or wait session stops it everywhere (the wait countdown is only asked on the
device you stop it from). A deep session can't be stopped from either side.

Breaks, stats and app picks stay per device. On the Mac, Quartzo.app is the
bridge between iCloud and the daemon, checking every 10 seconds; it only
syncs when it was signed with a provisioning profile (see below), otherwise
the menu bar shows sync as off.

### Building the iPhone app

Requirements: Xcode 16+, [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`) and a paid Apple Developer account.

1. In the [developer portal](https://developer.apple.com/account/resources),
   register the App Group `group.com.quartzo` and the iCloud container
   `iCloud.com.quartzo` (bundle IDs are created by Xcode's automatic signing).
   If those IDs are taken, change them in `ios/project.yml`,
   `ios/Shared/MobileState.swift`, `shared/QuartzoKit/CloudSync.swift` and
   `macos/scripts/build-app.sh`.
2. Generate and open the project:

   ```sh
   make ios QUARTZO_TEAM_ID=ABCDE12345
   ```

3. Run the `Quartzo` scheme on a real iPhone (Screen Time doesn't work in the
   simulator) and allow Screen Time access when asked.

The Family Controls entitlement works for development builds right away.
To ship through TestFlight or the App Store, request the distribution
entitlement for the app and its three extensions at
<https://developer.apple.com/contact/request/family-controls-distribution>.

`make ios-typecheck` typechecks the iPhone sources without Xcode (as Mac
Catalyst), and `make test-swift` runs the sync checks; both run in CI.

### Turning on sync on the Mac

Create a Developer ID provisioning profile for `com.quartzo.app` with the
iCloud capability and the `iCloud.com.quartzo` container, then build with:

```sh
SIGN_IDENTITY="Developer ID Application: …" TEAM_ID=ABCDE12345 \
PROVISIONING_PROFILE=path/to/Quartzo.provisionprofile make install-app
```

`ICLOUD_ENV=Development` points it at the development CloudKit environment
(the one debug iPhone builds use); the default is `Production`. In CI, add
the base64 profile as the `MACOS_PROVISIONING_PROFILE` secret next to the
signing secrets.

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
- iPhone: at most 50 sites are blocked, and only the sites, schedules and
  manual sessions sync; app picks, breaks and stats stay on each device.
- Anyone with an admin password can get around it (e.g. `launchctl bootout`).
  The goal is friction, not absolute security.

## License

MIT
