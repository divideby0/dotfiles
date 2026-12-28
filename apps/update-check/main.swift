// Update Check: reports outdated software and known CVEs, with notifications.
// It only reports; nothing is upgraded.
//
//   (no arguments)     open the last report (also what a notification click does)
//   --check            scan, write the report and notify (run daily by launchd)
//   --check --dry-run  scan and print the report; no notifications, no state
//
// CVE coverage is Homebrew formulae only (`brew vulns`, OSV.dev): casks, mise
// tools and App Store apps aren't scanned.

import AppKit
import UserNotifications

let home = FileManager.default.homeDirectoryForCurrentUser
let stateURL = home.appendingPathComponent(".local/state/dotfiles/updates.json")
let reportURL = home.appendingPathComponent("Library/Logs/dotfiles-updates.md")
let week: TimeInterval = 7 * 24 * 3600
let dryRun = CommandLine.arguments.contains("--dry-run")

// MARK: - Running commands

struct Output {
    let code: Int32
    let out: String
    let err: String
}

/// Runs a command found on PATH. Output goes to files, so a chatty command
/// can't block on a full pipe.
func run(_ args: [String], timeout: TimeInterval = 600) -> Output {
    let fm = FileManager.default
    let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let outURL = base.appendingPathExtension("out")
    let errURL = base.appendingPathExtension("err")
    fm.createFile(atPath: outURL.path, contents: nil)
    fm.createFile(atPath: errURL.path, contents: nil)
    defer {
        try? fm.removeItem(at: outURL)
        try? fm.removeItem(at: errURL)
    }

    var env = ProcessInfo.processInfo.environment
    env["PATH"] = [
        "/opt/homebrew/bin", "/usr/local/bin", "\(home.path)/.local/bin",
        "\(home.path)/.local/share/mise/shims", "/usr/bin", "/bin", "/usr/sbin",
    ].joined(separator: ":")
    env["HOMEBREW_NO_AUTO_UPDATE"] = "1"

    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = args
    process.environment = env
    process.currentDirectoryURL = home
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = try? FileHandle(forWritingTo: outURL)
    process.standardError = try? FileHandle(forWritingTo: errURL)

    let done = DispatchSemaphore(value: 0)
    process.terminationHandler = { _ in done.signal() }
    do { try process.run() } catch {
        return Output(code: 127, out: "", err: "\(args[0]): \(error.localizedDescription)")
    }
    if done.wait(timeout: .now() + timeout) == .timedOut {
        process.terminate()
        return Output(code: 124, out: "", err: "\(args[0]) timed out")
    }
    return Output(
        code: process.terminationStatus,
        out: (try? String(contentsOf: outURL, encoding: .utf8)) ?? "",
        err: ((try? String(contentsOf: errURL, encoding: .utf8)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines))
}

func json(_ text: String) -> [String: Any]? {
    (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
}

// MARK: - Checks (nil means "could not check", never "nothing found")

struct Upgrade {
    let name, have, latest: String
}

struct Vulnerability {
    let formula, version, id, severity, summary: String
    let fixed: [String]
    var key: String { "\(formula):\(id)" }
    var serious: Bool { severity == "CRITICAL" || severity == "HIGH" }
}

var problems: [String] = []

func brewUpgrades() -> [Upgrade]? {
    let result = run(["brew", "outdated", "--json=v2", "--greedy"])
    guard let data = json(result.out) else {
        problems.append("brew outdated: \(result.err)")
        return nil
    }
    return ["formulae", "casks"].flatMap { kind in
        (data[kind] as? [[String: Any]] ?? []).map { item in
            let have = (item["installed_versions"] as? [String])?.joined(separator: ", ")
                ?? item["installed_versions"] as? String ?? "?"
            return Upgrade(
                name: item["name"] as? String ?? "?", have: have,
                latest: item["current_version"] as? String ?? "?")
        }
    }
}

func miseUpgrades() -> [Upgrade]? {
    let result = run(["mise", "outdated", "--bump", "--json"])
    guard result.code == 0, let data = json(result.out.isEmpty ? "{}" : result.out) else {
        problems.append("mise outdated: \(result.err)")
        return nil
    }
    return data.keys.sorted().map { name in
        let item = data[name] as? [String: Any] ?? [:]
        return Upgrade(
            name: name, have: item["current"] as? String ?? "?",
            latest: item["bump"] as? String ?? item["latest"] as? String ?? "?")
    }
}

func lines(_ args: [String]) -> [String]? {
    let result = run(args)
    guard result.code == 0 else { return nil }
    return result.out.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
}

func vulnerabilities() -> [Vulnerability]? {
    let result = run(["brew", "vulns", "--json"])  // exits 1 when it finds any
    guard let data = json(result.out), let findings = data["findings"] as? [[String: Any]] else {
        problems.append("brew vulns: \(result.err)")
        return nil
    }
    if data["complete"] as? Bool == false {
        let skipped = result.err.split(separator: "\n").prefix(6).joined(separator: " ")
        problems.append("brew vulns: scan was incomplete. \(skipped)")
    }
    return findings.flatMap { finding in
        (finding["vulnerabilities"] as? [[String: Any]] ?? []).map { v in
            Vulnerability(
                formula: finding["formula"] as? String ?? "?",
                version: finding["version"] as? String ?? "?",
                id: v["id"] as? String ?? "?",
                severity: (v["severity"] as? String ?? "UNKNOWN").uppercased(),
                summary: v["summary"] as? String ?? "",
                fixed: v["fixed_versions"] as? [String] ?? [])
        }
    }
}

// MARK: - State, report, notifications

struct State: Codable {
    var seen: [String] = []
    var lastSummary: TimeInterval = 0
    var failingSince: TimeInterval = 0
}

struct Notice {
    let title, body: String
}

func report(
    found: [Vulnerability]?, brew: [Upgrade]?, mise: [Upgrade]?, appStore: [String]?,
    system: [String]?
) -> String {
    let stamp = DateFormatter()
    stamp.dateFormat = "yyyy-MM-dd HH:mm"
    var out = [
        "# Updates and CVEs, \(stamp.string(from: Date()))", "",
        "## Known vulnerabilities (Homebrew formulae only)", "",
    ]
    let order = ["CRITICAL", "HIGH", "MEDIUM", "LOW", "UNKNOWN"]
    let upgradable = Set((brew ?? []).map(\.name))
    if let found {
        if found.isEmpty { out.append("None found.") }
        let sorted = found.sorted {
            (order.firstIndex(of: $0.severity) ?? 9, $0.formula, $0.id)
                < (order.firstIndex(of: $1.severity) ?? 9, $1.formula, $1.id)
        }
        for v in sorted {
            let fix = upgradable.contains(v.formula)
                ? "upgrade available"
                : v.fixed.isEmpty ? "no fix listed" : "fixed in \(v.fixed.joined(separator: ", "))"
            out.append(
                "- **\(v.severity)** \(v.formula) \(v.version): "
                    + "[\(v.id)](https://osv.dev/\(v.id)) \(v.summary) (\(fix))")
        }
    } else {
        out.append("Not checked: see Problems.")
    }

    func section(_ title: String, _ rows: [String]?) {
        out += ["", "## \(title)", ""]
        guard let rows else { return out.append("Not checked.") }
        out += rows.isEmpty ? ["Up to date."] : rows.map { "- \($0)" }
    }
    let format = { (u: Upgrade) in "\(u.name): \(u.have) → \(u.latest)" }
    section("Homebrew upgrades (`brew upgrade --greedy`)", brew?.map(format))
    section("mise upgrades (`mise upgrade --bump`)", mise?.map(format))
    section("App Store (`mas upgrade`)", appStore)
    section("macOS (System Settings)", system)
    if !problems.isEmpty {
        out += ["", "## Problems", ""] + problems.map { "- \($0.prefix(400))" }
    }
    return out.joined(separator: "\n") + "\n"
}

func check() -> [Notice] {
    var state = (try? Data(contentsOf: stateURL))
        .flatMap { try? JSONDecoder().decode(State.self, from: $0) } ?? State()
    let now = Date().timeIntervalSince1970
    var notices: [Notice] = []

    let update = run(["brew", "update", "--quiet"])
    if update.code != 0 { problems.append("brew update: \(update.err)") }

    let found = vulnerabilities()
    let brew = brewUpgrades()
    let mise = miseUpgrades()
    let appStore = lines(["mas", "outdated"])
    let system = lines(["softwareupdate", "--list"])?
        .filter { $0.hasPrefix("* Label: ") }.map { String($0.dropFirst(9)) }

    let text = report(found: found, brew: brew, mise: mise, appStore: appStore, system: system)
    if dryRun {
        print(text)
        return []
    }
    try? FileManager.default.createDirectory(
        at: reportURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? text.write(to: reportURL, atomically: true, encoding: .utf8)

    if let found {
        let serious = found.filter(\.serious)
        let fresh = serious.filter { !state.seen.contains($0.key) }
        if !fresh.isEmpty {
            let names = Set(fresh.map(\.formula)).sorted()
            let more = names.count > 4 ? " and \(names.count - 4) more" : ""
            notices.append(Notice(
                title: "\(fresh.count) new high or critical CVE(s)",
                body: names.prefix(4).joined(separator: ", ") + more + ". Click for the report."))
        }
        state.seen = Set(serious.map(\.key)).sorted()
        state.failingSince = 0
    } else {
        // A scan that keeps failing must not look like "all clear"
        if state.failingSince == 0 { state.failingSince = now }
        if now - state.failingSince > 3 * 24 * 3600 {
            notices.append(Notice(title: "CVE check is failing", body: "Click for details."))
        }
    }

    if now - state.lastSummary > week {
        let counts = [
            (brew?.count ?? 0, "Homebrew"), (mise?.count ?? 0, "mise"),
            (appStore?.count ?? 0, "App Store"), (system?.count ?? 0, "macOS"),
        ].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
        if !counts.isEmpty {
            notices.append(Notice(title: "Upgrades available", body: counts.joined(separator: ", ")))
        }
        state.lastSummary = now
    }

    try? FileManager.default.createDirectory(
        at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? JSONEncoder().encode(state).write(to: stateURL)
    return notices
}

func openReport() {
    _ = run(["open", "-t", reportURL.path])
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard CommandLine.arguments.contains("--check") else {
            openReport()
            return NSApp.terminate(nil)
        }
        DispatchQueue.global().async {
            let notices = check()
            if notices.isEmpty { return DispatchQueue.main.async { NSApp.terminate(nil) } }
            self.post(notices)
        }
    }

    func post(_ notices: [Notice]) {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            let group = DispatchGroup()
            if granted {
                for notice in notices {
                    let content = UNMutableNotificationContent()
                    content.title = notice.title
                    content.body = notice.body
                    content.sound = .default
                    group.enter()
                    center.add(UNNotificationRequest(
                        identifier: UUID().uuidString, content: content, trigger: nil)
                    ) { _ in group.leave() }
                }
            } else {
                // Forget what was "seen", so it is announced once allowed
                try? FileManager.default.removeItem(at: stateURL)
                fputs("Notifications are not allowed for Update Check\n", stderr)
            }
            group.notify(queue: .main) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { NSApp.terminate(nil) }
            }
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        openReport()
        completionHandler()
    }
}

// A dry run needs no app, and no notification permission
if dryRun {
    _ = check()
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
