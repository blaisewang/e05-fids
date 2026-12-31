import Foundation

/// The RapidAPI keys in ~/.rapidapi, one per file. A file next to the configuration remembers what
/// the server said about each key's quota, by file name. The keys themselves are never written or logged.
public struct KeyRing {
    struct Key { let name: String, secret: String, changed: Date }
    struct Quota: Codable, Equatable {
        var changed: Date                       // of the key file: a new key starts with a clean record
        var calls: Int?, resets: Date?, used: Date?
        var refused = false
    }
    public static let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".rapidapi")

    let stateURL: URL
    let keys: [Key]
    private(set) var skipped = [String]()
    private(set) var quotas: [String: Quota]

    init(directory: URL = KeyRing.directory, stateURL: URL = Config.directory.appendingPathComponent("quota.json")) {
        self.stateURL = stateURL
        quotas = (try? JSONDecoder().decode([String: Quota].self, from: Data(contentsOf: stateURL))) ?? [:]
        var found = [Key]()
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let name = file.lastPathComponent
            guard let a = try? FileManager.default.attributesOfItem(atPath: file.resolvingSymlinksInPath().path),
                  a[.type] as? FileAttributeType == .typeRegular else { continue }
            guard (a[.posixPermissions] as? Int ?? 0o777) & 0o077 == 0 else { skipped.append("\(name) is open to other users, run chmod 600 on it"); continue }
            guard let text = try? String(contentsOf: file, encoding: .utf8),
                  let secret = text.split(whereSeparator: \.isWhitespace).first else { skipped.append("\(name) is empty"); continue }
            found.append(Key(name: name, secret: String(secret), changed: a[.modificationDate] as? Date ?? .distantPast))
        }
        keys = found
        for k in found where abs(quotas[k.name]?.changed.timeIntervalSince(k.changed) ?? .infinity) > 1 { quotas[k.name] = Quota(changed: k.changed) }
        quotas = quotas.filter { q in found.contains { $0.name == q.key } }
    }

    func left(_ key: Key, _ now: Date) -> Int? {
        guard let q = quotas[key.name], let calls = q.calls, let resets = q.resets, resets > now else { return nil }
        return calls
    }

    /// Keys worth trying, the fullest first, so that all of them empty at the same pace.
    func ready(_ now: Date) -> [Key] {
        func rank(_ k: Key) -> (Int, Int, Date) {
            (quotas[k.name]!.refused ? 1 : 0, -(left(k, now) ?? Int(Int32.max)), quotas[k.name]!.used ?? .distantPast)
        }
        return keys.filter { left($0, now) != 0 }.sorted { rank($0) < rank($1) }
    }

    /// Reads "x-ratelimit-<what>-limit/-remaining/-reset". The smallest allowance is the one that counts.
    mutating func note(_ key: Key, _ response: HTTPURLResponse, _ body: Data, cost: Int, now: Date) {
        var q = quotas[key.name]!
        var headers = [String: Int]()
        for (name, value) in response.allHeaderFields { headers["\(name)".lowercased()] = Int("\(value)") }
        let limits = headers.compactMap { name, n -> (Int, Date)? in
            guard name.hasPrefix("x-ratelimit-"), name.hasSuffix("-remaining") else { return nil }
            let reset = headers[name.replacingOccurrences(of: "-remaining", with: "-reset")] ?? 3600
            return (max(0, name.contains("units") ? n / cost : n), now.addingTimeInterval(Double(reset)))
        }
        if let least = limits.min(by: { $0.0 < $1.0 }) { (q.calls, q.resets) = least }
        if response.statusCode == 429, q.calls != 0, String(decoding: body, as: UTF8.self).lowercased().contains("quota") {
            q.calls = 0; q.resets = now.addingTimeInterval(3600)
        }
        q.refused = [401, 403].contains(response.statusCode)
        q.used = now
        quotas[key.name] = q
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? e.encode(quotas).write(to: stateURL, options: .atomic)
    }

    func summary(_ now: Date) -> String {
        let day = format("yyyy-MM-dd HH:mm", .current)
        let known = keys.map { k -> String in
            if quotas[k.name]!.refused { return "\(k.name) refused by RapidAPI" }
            guard let n = left(k, now) else { return "\(k.name) not used yet" }
            return n > 0 ? "\(k.name) \(n) calls left" : "\(k.name) used up until \(day.string(from: quotas[k.name]!.resets!))"
        } + skipped
        return known.isEmpty ? "no key in ~/.rapidapi" : known.joined(separator: ", ")
    }
}

/// Departures of almost any airport from AeroDataBox through RapidAPI, one request per download.
/// When no key has quota left the fallback airport takes over until one has.
public struct AeroDataBox: Provider {
    static let host = "aerodatabox.p.rapidapi.com"
    /// Quota units of one request (a "Tier 2" endpoint), and the longest time span every plan allows.
    static let cost = 2, minutes = 720

    typealias Send = (URLRequest) async throws -> (Data, HTTPURLResponse)
    let airport: String
    let fallback: Provider?
    var ring: () -> KeyRing = { KeyRing() }
    var send: Send = AeroDataBox.request

    public func fetch(now: Date) async throws -> Schedule {
        var ring = self.ring(), busy = false
        for key in ring.ready(now) {
            var r = URLRequest(url: URL(string: "https://\(Self.host)/flights/airports/iata/\(airport)?offsetMinutes=-10&durationMinutes=\(Self.minutes)"
                + "&direction=Departure&withLeg=true&withCancelled=true&withCodeshared=true&withCargo=false&withPrivate=false")!,
                cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 40)
            r.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            r.setValue(Self.host, forHTTPHeaderField: "x-rapidapi-host")
            r.setValue(key.secret, forHTTPHeaderField: "x-rapidapi-key")
            let (data, response) = try await send(r)
            ring.note(key, response, data, cost: Self.cost, now: now)
            switch response.statusCode {
            case 200, 204:
                var s = try Self.parse(response.statusCode == 204 ? Data("{}".utf8) : data, airport: airport, now: now)
                s.source = "AeroDataBox, \(ring.summary(now))"
                return s
            case 401, 403: continue
            case 429: busy = busy || ring.left(key, now) != 0
            default: throw FIDSError("HTTP \(response.statusCode) from AeroDataBox")
            }
        }
        if busy { throw FIDSError("AeroDataBox asks to slow down (HTTP 429)") }
        let reason = "no quota for \(airport): \(ring.summary(now))"
        guard let fallback else { throw FIDSError(reason) }
        var s = try await fallback.fetch(now: now)
        s.note = "\(reason). Showing \(s.iata) instead"
        return s
    }

    /// Redirects are not followed: the key must not travel to another host.
    private final class Stay: NSObject, URLSessionTaskDelegate {
        func urlSession(_: URLSession, task: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest _: URLRequest) async -> URLRequest? { nil }
    }
    static func request(_ r: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await URLSession.shared.data(for: r, delegate: Stay())
        guard let http = response as? HTTPURLResponse else { throw FIDSError("no HTTP answer from AeroDataBox") }
        return (data, http)
    }

    // MARK: parsing

    struct Answer: Decodable { let departures: [Entry]? }
    struct Entry: Decodable {
        struct Time: Decodable { let utc: String, local: String }
        struct Airport: Decodable { let iata: String?, name: String? }
        struct Airline: Decodable { let iata: String?, name: String? }
        struct Leg: Decodable { let airport: Airport?, scheduledTime: Time?, revisedTime: Time?, terminal: String?, gate: String?, checkInDesk: String? }
        let number: String, status: String?, codeshareStatus: String?
        let departure: Leg, arrival: Leg, airline: Airline?
    }
    /// The feed names some cities after the district the airport stands in.
    static let cities = ["XIY": "Xi'an", "DLU": "Dali", "DYG": "Zhangjiajie", "MFM": "Macau", "GMP": "Seoul", "TXN": "Huangshan",
        "UBN": "Ulaanbaatar", "LED": "St Petersburg", "HND": "Tokyo Haneda", "NRT": "Tokyo Narita",
        "JNH": "Jiaxing", "NZH": "Manzhouli", "YTY": "Yangzhou"]
    /// Airports that it lists by name only, without their code.
    static let codes = ["Jiaxing Nanhu": "JNH", "Manzhouli": "NZH", "Yangzhou Taizhou": "YTY"]

    static func parse(_ raw: Data, airport: String, now: Date) throws -> Schedule {
        let list = try JSONDecoder().decode(Answer.self, from: raw).departures ?? []
        let stamp = format("yyyy-MM-dd HH:mm'Z'", TimeZone(identifier: "UTC")!)
        // One aircraft is listed once per marketing flight, and sometimes twice.
        var groups: [String: [Entry]] = [:], order = [String]()
        for e in list {
            guard let t = e.departure.scheduledTime else { continue }
            let key = [t.utc, e.arrival.airport?.iata ?? e.arrival.airport?.name ?? "", e.departure.terminal ?? "", e.departure.gate ?? ""].joined(separator: "|")
            if groups[key] == nil { order.append(key) }
            if groups[key]?.contains(where: { $0.number == e.number }) != true { groups[key, default: []].append(e) }
        }
        var flights = [Flight]()
        for key in order {
            let group = groups[key]!, real = group.filter { $0.codeshareStatus != "IsCodeshared" }
            // Without a gate, two operators at the same minute are two aircraft and the shares cannot be told apart.
            let apart = real.count > 1 && (group[0].departure.gate ?? "").isEmpty
            for e in apart ? real : [real.first ?? group[0]] {
                guard let time = stamp.date(from: e.departure.scheduledTime!.utc) else { continue }
                let number = { (e: Entry) in e.number.replacingOccurrences(of: " ", with: "") }
                var f = Flight(scheduled: time)
                f.number = number(e)
                f.place = e.arrival.airport?.iata ?? codes[e.arrival.airport?.name ?? ""] ?? "---"
                f.city = cities[f.place] ?? e.arrival.airport?.name ?? f.place
                f.airline = airlineNames[e.airline?.iata ?? String(f.number.prefix(2))]
                    ?? (e.airline?.name ?? "").split(separator: " ").joined(separator: " ")
                f.gate = e.departure.gate ?? ""
                f.terminal = e.departure.terminal.map { $0.first?.isNumber == true ? "T\($0)" : $0 } ?? ""
                f.desk = desk(e.departure.checkInDesk ?? "")
                let shares = apart ? [] : group.map(number).filter { $0 != f.number }.prefix(2)
                // The free plan asks for a visible credit.
                f.footnote = shares.isEmpty ? "DATA AERODATABOX" : shares.joined(separator: " ")
                let at = e.departure.revisedTime.flatMap { stamp.date(from: $0.utc) }.flatMap { $0 == time ? nil : $0 }
                f.status = status(e.status ?? "", late: at.map { $0.timeIntervalSince(time) })
                f.estimated = f.status == .cancelled ? nil : at
                flights.append(f)
            }
        }
        let zone = list.first?.departure.scheduledTime.flatMap { offset($0.local) } ?? .current
        return Schedule(iata: airport, name: airport, zone: zone, flights: flights, fetched: now)
    }

    /// "2026-12-30 11:25+08:00"
    static func offset(_ local: String) -> TimeZone? {
        let end = local.suffix(6), parts = end.dropFirst().split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, let sign = end.first, sign == "+" || sign == "-" else { return nil }
        return TimeZone(secondsFromGMT: (sign == "-" ? -60 : 60) * (parts[0] * 60 + parts[1]))
    }

    /// The badge has room for three characters: "E01-E22G01-G10" becomes the islands "EG", "101-110" becomes "101".
    static func desk(_ text: String) -> String {
        var islands = ""
        for c in text.uppercased() where c.isLetter && !islands.contains(c) { islands.append(c) }
        return String((islands.isEmpty ? String(text.prefix { $0.isNumber }) : islands).prefix(3))
    }

    static func status(_ word: String, late: TimeInterval?) -> Status {
        switch word {
        case "Boarding": return .boarding
        case "GateClosed": return .gateClosed
        case "Departed", "EnRoute", "Approaching", "Arrived", "Diverted": return .departed
        case "Canceled": return .cancelled
        case "Delayed": return .delayed
        default: return late.map { $0 >= 900 ? .delayed : .estimated } ?? .scheduled      // also "maybe cancelled"
        }
    }
}
