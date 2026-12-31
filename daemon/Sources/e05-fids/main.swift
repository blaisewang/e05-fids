import FIDSCore
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
let usage = """
usage: e05-fids <command> [--config FILE]
  run    keep the badge up to date until stopped
  show   download once and print the board, no Bluetooth
  language en|zh   words and names on the badge
"""
var arguments = Array(CommandLine.arguments.dropFirst())
var configURL = Config.defaultURL
if let i = arguments.firstIndex(of: "--config"), i + 1 < arguments.count {
    configURL = URL(fileURLWithPath: arguments[i + 1])
    arguments.removeSubrange(i...i + 1)
}

func log(_ text: String) {
    print(ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withInternetDateTime]), text)
}

func table(_ s: Schedule, _ config: Config) -> String {
    let hm = DateFormatter()
    hm.locale = Locale(identifier: "en_US_POSIX"); hm.timeZone = s.zone; hm.dateFormat = "HH:mm"
    func pad(_ t: String, _ n: Int) -> String { t.count >= n ? String(t.prefix(n)) : t + String(repeating: " ", count: max(1, n - t.count - t.filter { badgeFont.contains($0) }.count)) }
    let rows = s.current(config, now: Date()).map { config.chinese ? $0.inChinese() : $0 }.map { f in
        [pad(hm.string(from: f.scheduled), 6), pad(f.estimated.map(hm.string) ?? "", 6), pad(f.number, 8), pad(f.place, 4),
         pad(f.city, 20), pad(f.gate, 5), pad(f.terminal, 4), pad(f.desk, 5), pad("\(f.status)", 13), f.airline + (f.stop.isEmpty ? "" : ", via \(f.stopCity)")].joined(separator: " ")
    }
    return ([s.note, "\(s.name)  departures  \(hm.string(from: Date()))"] + rows + [s.source]).filter { !$0.isEmpty }.joined(separator: "\n")
}

final class Daemon {
    struct State: Codable {
        var link = "starting", badge = "", airport = "", flights = 0, error = "", source = "", note = ""
        var fetched: Date?, delivered: Date?
        var diag: Diag?
        var power: Power?
    }
    struct Diag: Codable { var uptime = 0, boards = 0, reads = 0, failures = 0, raw = "", x = 0, y = 0, touchLine = 0, buttons = 0, screen = 0, keyLevel = 0, lastKey = 0, lit = true, brightness = 0, volume = 0, speaker = "", freeMemory = 0 }

    var config: Config
    var schedule: Schedule?
    var state = State()
    let link = Link()
    var wake: DispatchWorkItem?
    var fetching = false, gate = Gate(), held = "", lowest = 0, lastFetch = Date.distantPast, powerLogged = Date.distantPast, watchUntil = Date.distantPast
    let statusURL = Config.directory.appendingPathComponent("status.json")
    var signals = [DispatchSourceSignal](), untranslated = false

    init() throws {
        config = try Config.load(configURL)
        _ = try makeProvider(config)
        choose()
        link.compose = { [unowned self] room, font, stops, longest in
            if config.chinese, font.isEmpty, !untranslated { log("this badge firmware has no Chinese, sending English") }
            untranslated = config.chinese && font.isEmpty
            return schedule.map { $0.payload(self.config, now: Date(), room: room, font: font, stops: stops, longest: longest) }
        }
        link.settings = { [unowned self] in Wire.settings(self.config) }
        link.onState = { [unowned self] s in
            if s != state.link { log(s) }
            state.link = s; state.badge = link.name; save()
        }
        link.onFound = { log($0) }
        link.onAccepted = { [unowned self] in
            if state.delivered == nil { log("board delivered") }
            state.delivered = Date(); save(); link.requestDiag()
            if config.badge.isEmpty, link.bound == nil, let id = link.current {
                link.bound = id
                try? Data(id.uuidString.utf8).write(to: Config.badgeURL)
                log("staying with \(link.name), run \"fids forget\" to use another badge")
            }
        }
        link.onRefresh = { [unowned self] in gate.woken(); refresh(minimumAge: config.metered ? Double(config.interval(after: schedule)) : 15) }
        link.onReady = { [unowned self] in gate.connected(); link.requestDiag() }
        link.onDiag = { [unowned self] d in
            note(Self.decode(d), Power(diagnostics: d)); save(); poll()
            gate.seen(lit: state.diag?.lit ?? true)
            if gate.open { refresh(minimumAge: 0) } else if gate.held { hold("the screen is off, the next download waits until it is lit") }
        }
    }

    func choose() {
        link.wanted = config.badge
        link.bound = (try? String(contentsOf: Config.badgeURL, encoding: .utf8)).flatMap { UUID(uuidString: $0) }
    }

    func note(_ diag: Diag, _ power: Power?) {
        let restarted = state.diag.map { diag.uptime < $0.uptime } ?? true || power?.firmware != state.power?.firmware
        if let p = power {
            if restarted {
                log("firmware \(p.firmware), up \(diag.uptime) s after \(p.restart), \(p.summary)")
                log(p.rescueArmed ? "rescue key is armed" : "WARNING: the rescue key is not armed")
            } else if state.power.map({ p.differs(from: $0) }) ?? true || !p.usb && Date().timeIntervalSince(powerLogged) > 240 {
                powerLogged = Date()        // without USB every reading counts, they show how long the cell lasts
                log(p.summary + (diag.lit ? "" : ", screen off"))
            }
        }
        if diag.freeMemory > 0, restarted || diag.freeMemory < lowest - 1024 {
            lowest = diag.freeMemory
            log("free memory \(diag.freeMemory / 1024) KB")
        }
        if !diag.speaker.isEmpty, diag.speaker != state.diag?.speaker { log("speaker \(diag.speaker), volume \(diag.volume)%, brightness \(diag.brightness)%") }
        state.diag = diag; state.power = power
    }

    static func decode(_ d: Data) -> Diag {
        let b = [UInt8](d)
        guard b.count >= 20 else { return Diag() }
        func u32(_ i: Int) -> Int { Int(b[i]) | Int(b[i + 1]) << 8 | Int(b[i + 2]) << 16 | Int(b[i + 3]) << 24 }
        let more = b.count >= 44, tuned = b.count >= 48
        let speaker = ["not used yet", "works", "busy", "FAILED to open", "STUCK while playing"]
        return Diag(uptime: u32(0) / 1000, boards: u32(4), reads: Int(b[8]), failures: Int(b[9]),
                    raw: b[10..<16].map { String(format: "%02x", $0) }.joined(separator: " "),
                    x: Int(b[12] & 15) << 8 | Int(b[13]), y: Int(b[14] & 15) << 8 | Int(b[15]),
                    touchLine: Int(b[16]), buttons: Int(b[17]), screen: Int(b[18]),
                    keyLevel: more ? Int(b[40]) | Int(b[41]) << 8 : 0, lastKey: more ? Int(b[42]) : 0, lit: !more || b[43] != 0,
                    brightness: tuned ? Int(b[45]) : 0, volume: tuned ? Int(b[46]) : 0,
                    speaker: tuned ? Int(b[47]) < speaker.count ? speaker[Int(b[47])] : "?" : "",
                    freeMemory: b.count >= 50 ? (Int(b[48]) | Int(b[49]) << 8) * 16 : 0)
    }

    func save() {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        try? e.encode(state).write(to: statusURL, options: .atomic)
    }
    /// SIGUSR1 streams touch and button readings for a while, for checking the panel orientation.
    func poll() {
        guard Date() < watchUntil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.link.requestDiag() }
    }

    func start() {
        for (number, action) in [(SIGHUP, { [unowned self] in log("reload"); refresh(minimumAge: 0) }),
                                 (SIGUSR1, { [unowned self] in watchUntil = Date().addingTimeInterval(30); link.requestDiag() }),
                                 (SIGUSR2, { [unowned self] in log("new settings"); reread(); link.push() })] as [(Int32, () -> Void)] {
            signal(number, SIG_IGN)
            let s = DispatchSource.makeSignalSource(signal: number, queue: .main)
            s.setEventHandler(handler: action)
            s.resume()
            signals.append(s)
        }
        link.start()
        hold("the first download waits for a badge")
        topUp()
    }
    func hold(_ reason: String) {
        if reason != held { log(reason) }
        held = reason
    }

    /// The badge drops flights as they leave and holds 30 at most. Between two downloads the
    /// later ones already here fill its pages again, which costs no quota.
    func topUp() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 300) { [weak self] in
            guard let self else { return }
            // Never an empty list: after a long pause the badge keeps its last page instead.
            if !fetching, let s = schedule, case let n = s.current(config, now: Date()).count, n > 0 {
                state.flights = n
                link.push()
            } else { link.requestDiag() }
            topUp()
        }
    }

    func reread() {
        do {
            let fresh = try Config.load(configURL)
            _ = try makeProvider(fresh)
            config = fresh
            choose()
        } catch { report("config ignored: \(error)") }
    }

    func refresh(minimumAge: Double) {
        // A recent download is good enough: send it again so the badge gets an answer.
        if Date().timeIntervalSince(lastFetch) < minimumAge { link.push(); return }
        guard !fetching else { return }
        wake?.cancel()
        reread()
        let config = self.config
        guard link.ready else { gate.expired(); hold("no badge connected, the next download waits for it"); return }
        gate.started(); held = ""; fetching = true
        Task { @MainActor in
            do {
                let s = try await makeProvider(config).fetch(now: Date())
                self.schedule = s
                self.lastFetch = Date()
                if s.note != self.state.note { log(s.note.isEmpty ? "back to \(s.iata)" : s.note) }
                self.state.note = s.note; self.state.source = s.source
                self.state.airport = s.iata; self.state.fetched = s.fetched
                self.state.flights = s.current(config, now: Date()).count
                self.report("")
            } catch { self.report("download failed: \((error as? FIDSError)?.description ?? error.localizedDescription)") }
            self.fetching = false
            // After a failure the old flights go out again: the badge marks them stale by itself.
            self.link.push()
            // Whether it goes out is decided when the badge answers, see onDiag.
            let next = DispatchWorkItem { self.gate.expired(); self.link.requestDiag() }
            self.wake = next
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(config.interval(after: self.schedule)), execute: next)
        }
    }
    func report(_ error: String) {
        if error != state.error { log(error.isEmpty ? "downloads work again" : error) }
        state.error = error; save()
    }
}

do {
    switch arguments.first {
    case "run":
        let daemon = try Daemon()
        log("starting, provider \(daemon.config.provider)")
        daemon.start()
        withExtendedLifetime(daemon) { RunLoop.main.run() }
    case "show":
        let config = try Config.load(configURL)
        print(table(try await makeProvider(config).fetch(now: Date()), config))
    case "language" where ["en", "zh"].contains(arguments.last):
        try Config.set("language", to: arguments[1], in: configURL)
    default:
        print(usage)
        exit(arguments.isEmpty || arguments.first == "help" ? 0 : 2)
    }
} catch {
    FileHandle.standardError.write(Data("e05-fids: \(error)\n".utf8))
    exit(1)
}
