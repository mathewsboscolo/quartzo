import AppKit
import Foundation
import os

private let log = Logger(subsystem: "com.quartzo.app", category: "browser-guard")

@MainActor
final class BrowserGuard {
    struct Browser {
        let bundleID: String
        let name: String
        var replacesTabs = false
    }

    static let browsers = [
        Browser(bundleID: "com.apple.Safari", name: "Safari"),
        Browser(bundleID: "com.google.Chrome", name: "Google Chrome"),
        Browser(bundleID: "company.thebrowser.dia", name: "Dia", replacesTabs: true),
        Browser(bundleID: "company.thebrowser.Browser", name: "Arc"),
        Browser(bundleID: "com.brave.Browser", name: "Brave"),
        Browser(bundleID: "com.microsoft.edgemac", name: "Microsoft Edge"),
        Browser(bundleID: "com.vivaldi.Vivaldi", name: "Vivaldi"),
    ]

    var onDenied: ((String) -> Void)?

    private var inFlight = Set<String>()
    private var warned = Set<String>()
    private var wasBlocking = false
    private var restorePending = false
    private let pageURL = Bundle.main.url(forResource: "blocked", withExtension: "html")

    func tick(status: Status?, now: Date) {
        let blocking = status.map { $0.active && !$0.onBreak(now) && !$0.siteList.isEmpty } ?? false
        defer { wasBlocking = blocking }
        guard let page = pageURL else { return }

        if !blocking {
            if wasBlocking { restorePending = true }
            if restorePending {
                restorePending = !runEverywhere(script: Self.restoreScript, args: [page.absoluteString])
            }
            return
        }
        restorePending = false
        guard let st = status, let until = st.endsAt else { return }

        var query = URLComponents()
        query.queryItems = [
            URLQueryItem(name: "until", value: String(Int(until.timeIntervalSince1970 * 1000))),
            URLQueryItem(name: "start", value: String(Int((st.startedAt ?? now).timeIntervalSince1970 * 1000))),
            URLQueryItem(name: "name", value: st.name ?? ""),
        ]
        let base = page.absoluteString + "?" + (query.percentEncodedQuery ?? "")

        runEverywhere(script: Self.blockScript, args: [base] + st.siteList)
    }

    @discardableResult
    private func runEverywhere(script: String, args: [String]) -> Bool {
        var all = true
        for browser in Self.browsers {
            guard NSRunningApplication.runningApplications(withBundleIdentifier: browser.bundleID).first != nil else { continue }
            guard !inFlight.contains(browser.bundleID) else {
                all = false
                continue
            }
            inFlight.insert(browser.bundleID)
            Task.detached {
                let result = Self.run(script: script, browser: browser, args: args)
                await MainActor.run { self.finish(browser, result) }
            }
        }
        return all
    }

    private func finish(_ browser: Browser, _ result: Result<Void, ScriptError>) {
        inFlight.remove(browser.bundleID)
        if case .failure(.notAllowed) = result, warned.insert(browser.bundleID).inserted {
            onDenied?("Allow Quartzo to control \(browser.name) in System Settings › Privacy & Security › Automation to show the block page there.")
        }
        switch result {
        case .success:
            warned.remove(browser.bundleID)
        case .failure(.notAllowed):
            log.error("\(browser.name, privacy: .public): automation not allowed")
        case .failure(.failed(let message)):
            log.error("\(browser.name, privacy: .public): \(message, privacy: .public)")
        }
    }

    enum ScriptError: Error {
        case notAllowed
        case failed(String)
    }

    nonisolated private static func run(script: String, browser: Browser, args: [String]) -> Result<Void, ScriptError> {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        let source = (script + (browser.replacesTabs ? replaceTab : setTabURL))
            .replacingOccurrences(of: "BUNDLE_ID", with: browser.bundleID)
        process.arguments = ["-e", source] + args
        let stderr = Pipe()
        process.standardError = stderr
        process.standardOutput = Pipe()
        do {
            try process.run()
        } catch {
            return .failure(.failed(error.localizedDescription))
        }
        process.waitUntilExit()
        guard process.terminationStatus != 0 else { return .success(()) }
        let message = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return message.contains("-1743") ? .failure(.notAllowed) : .failure(.failed(message))
    }

    nonisolated private static let setTabURL = """

    on navigate(wi, ti, newURL)
        tell application id "BUNDLE_ID" to set URL of tab ti of window wi to newURL
    end navigate
    """

    nonisolated private static let replaceTab = """

    on navigate(wi, ti, newURL)
        tell application id "BUNDLE_ID"
            set w to window wi
            set oldTab to tab ti of w
            set oldID to id of oldTab
            set wasFocused to isFocused of oldTab
            set newTab to make new tab at end of tabs of w with properties {URL:newURL}
            if wasFocused then focus newTab
            close (tab id oldID of w)
        end tell
    end navigate
    """

    nonisolated private static let blockScript = """
    on hostOf(u)
        set saved to AppleScript's text item delimiters
        set AppleScript's text item delimiters to "://"
        set afterScheme to text item 2 of u
        set AppleScript's text item delimiters to "/"
        set h to text item 1 of afterScheme
        set AppleScript's text item delimiters to ":"
        set h to text item 1 of h
        set AppleScript's text item delimiters to saved
        return h
    end hostOf

    on blockedDomain(u, domains)
        if u does not start with "http" or u does not contain "://" then return ""
        set h to my hostOf(u)
        repeat with d in domains
            set d to d as text
            if h is d or h ends with ("." & d) then return d
        end repeat
        return ""
    end blockedDomain

    on run argv
        set base to item 1 of argv
        set domains to rest of argv
        tell application id "BUNDLE_ID"
            set allURLs to URL of every tab of every window
            repeat with wi from 1 to count of allURLs
                set urls to item wi of allURLs
                repeat with ti from (count of urls) to 1 by -1
                    set u to item ti of urls
                    if u is not missing value then
                        set d to my blockedDomain(u, domains)
                        if d is not "" then my navigate(wi, ti, base & "&site=" & d)
                    end if
                end repeat
            end repeat
        end tell
    end run
    """

    nonisolated private static let restoreScript = """
    on siteOf(u)
        set saved to AppleScript's text item delimiters
        set AppleScript's text item delimiters to "&site="
        if (count of text items of u) < 2 then
            set AppleScript's text item delimiters to saved
            return ""
        end if
        set s to text item 2 of u
        set AppleScript's text item delimiters to "&"
        set s to text item 1 of s
        set AppleScript's text item delimiters to saved
        return s
    end siteOf

    on run argv
        set page to item 1 of argv
        tell application id "BUNDLE_ID"
            set allURLs to URL of every tab of every window
            repeat with wi from 1 to count of allURLs
                set urls to item wi of allURLs
                repeat with ti from (count of urls) to 1 by -1
                    set u to item ti of urls
                    if u is not missing value and u starts with page then
                        set s to my siteOf(u)
                        if s is not "" then my navigate(wi, ti, "https://" & s)
                    end if
                end repeat
            end repeat
        end tell
    end run
    """
}
