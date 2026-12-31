import Foundation

public protocol Provider { func fetch(now: Date) async throws -> Schedule }

public func makeProvider(_ config: Config) throws -> Provider {
    switch config.provider.lowercased() {
    case "aerodatabox":
        guard config.airport.count == 3, config.airport.allSatisfy({ $0.isASCII && $0.isLetter }) else { throw FIDSError("\"airport\" needs a three-letter code such as PEK") }
        guard config.fallback.lowercased() != "aerodatabox" else { throw FIDSError("\"fallback\" needs another provider") }
        var spare = config
        spare.provider = config.fallback
        return AeroDataBox(airport: config.airport, fallback: config.fallback.isEmpty ? nil : try makeProvider(spare))
    case "hkg": return HongKong()
    case "tpe": return Taoyuan()
    case "command":
        guard !config.command.isEmpty else { throw FIDSError("provider \"command\" needs a \"command\" array") }
        return CommandProvider(command: config.command)
    case "demo": return Demo()
    default: throw FIDSError("unknown provider \"\(config.provider)\", use aerodatabox, hkg, tpe, command or demo")
    }
}

let userAgent = "e05-fids/1.2.2"

func download(_ address: String) async throws -> Data {
    var request = URLRequest(url: URL(string: address)!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
    request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
    let (data, response) = try await URLSession.shared.data(for: request)
    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard code == 200 else { throw FIDSError("HTTP \(code) from \(request.url!.host ?? "server")") }
    return data
}

func calendar(_ zone: TimeZone) -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; return c }
func format(_ pattern: String, _ zone: TimeZone) -> DateFormatter {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = zone; f.dateFormat = pattern
    return f
}

/// Hong Kong International Airport, the public feed behind its own flight pages. No key.
public final class HongKong: Provider {
    static let zone = TimeZone(identifier: "Asia/Hong_Kong")!
    static let base = "https://www.hongkongairport.com/flightinfo-rest/rest/"
    struct Day: Decodable { let date: String; let list: [Entry] }
    struct Entry: Decodable {
        struct Number: Decodable { let no: String; let airline: String }
        let time: String, flight: [Number], status: String?
        let destination: [String]
        let terminal: String?, aisle: String?, gate: String?
    }
    struct Name: Decodable { let code: String; let description: [String] }
    private static var names: [String: [String: String]] = [:]

    public init() {}

    public func fetch(now: Date) async throws -> Schedule {
        let day = format("yyyy-MM-dd", Self.zone)
        var dates = [now]
        // Late in the evening the board already needs tomorrow's first flights.
        if calendar(Self.zone).component(.hour, from: now) >= 18 { dates.append(now.addingTimeInterval(86400)) }
        var days = [Day]()
        for d in dates {
            let raw = try await download(Self.base + "flights?date=\(day.string(from: d))&lang=en&cargo=false&arrival=false")
            days += try JSONDecoder().decode([Day].self, from: raw)
        }
        let cities = await Self.lookup("airports"), airlines = await Self.lookup("airlines")
        return Schedule(iata: "HKG", name: "HONG KONG  HKG", zone: Self.zone,
                        flights: Self.parse(days, cities: cities, airlines: airlines), fetched: now)
    }

    /// Names are a nicety: a failed lookup leaves the codes on the board.
    static func lookup(_ kind: String) async -> [String: String] {
        if let known = names[kind] { return known }
        guard let raw = try? await download(base + kind), let list = try? JSONDecoder().decode([Name].self, from: raw) else { return [:] }
        let map = Dictionary(list.compactMap { n in n.description.first.map { (n.code, $0) } }, uniquingKeysWith: { a, _ in a })
        names[kind] = map
        return map
    }

    static func parse(_ days: [Day], cities: [String: String], airlines: [String: String]) -> [Flight] {
        let stamp = format("yyyy-MM-dd HH:mm", zone), dated = format("dd/MM/yyyy HH:mm", zone)
        var seen = Set<String>(), out = [Flight]()
        func city(_ code: String) -> String { cities[code].map { String($0.prefix { $0 != "/" }) } ?? code }   // "Seoul/ICN"
        for day in days {
            for e in day.list {
                guard let first = e.flight.first, let time = stamp.date(from: "\(day.date) \(e.time)"),
                      seen.insert("\(day.date) \(e.time) \(first.no)").inserted else { continue }
                var f = Flight(scheduled: time)
                f.number = first.no.replacingOccurrences(of: " ", with: "")
                f.place = e.destination.last ?? ""
                f.city = city(f.place)
                f.airline = airlines[first.airline] ?? first.airline
                f.gate = e.gate ?? ""
                f.terminal = e.terminal ?? ""
                f.desk = e.aisle ?? ""
                if e.destination.count > 1, let stop = e.destination.first { f.stop = stop; f.stopCity = city(stop) }
                f.footnote = e.flight.dropFirst().prefix(2)
                    .map { $0.no.replacingOccurrences(of: " ", with: "") }.joined(separator: " ")
                (f.status, f.estimated) = status(e.status ?? "", scheduled: time, day: day.date, stamp: stamp, dated: dated)
                out.append(f)
            }
        }
        return out
    }

    static func status(_ text: String, scheduled: Date, day: String, stamp: DateFormatter, dated: DateFormatter) -> (Status, Date?) {
        let words = text.split(separator: " "), lower = text.lowercased()
        var at: Date?
        if let clock = words.first(where: { $0.count == 5 && $0.contains(":") }) {
            if let d = words.last, d.hasPrefix("(") { at = dated.date(from: d.trimmingCharacters(in: ["(", ")"]) + " \(clock)") }
            else { at = stamp.date(from: "\(day) \(clock)") }
        }
        if lower.hasPrefix("dep") { return (.departed, at) }
        if lower.hasPrefix("est") {
            guard let at, at != scheduled else { return (.scheduled, nil) }
            return (at.timeIntervalSince(scheduled) >= 900 ? .delayed : .estimated, at)
        }
        if lower.contains("boarding soon") { return (.boardingSoon, nil) }
        if lower.contains("final call") { return (.finalCall, nil) }
        if lower.contains("boarding") { return (.boarding, nil) }
        if lower.contains("gate closed") { return (.gateClosed, nil) }
        if lower.contains("cancel") { return (.cancelled, nil) }
        if lower.contains("delay") { return (.delayed, at) }
        return (.scheduled, nil)
    }
}

/// Names the feeds leave out or cut short ("China" for China Airlines).
let airlineNames = ["CI": "China Airlines", "BR": "EVA Air", "JX": "Starlux Airlines", "IT": "Tigerair Taiwan", "B7": "UNI Air",
    "AE": "Mandarin Airlines", "CX": "Cathay Pacific", "UO": "HK Express", "HX": "Hong Kong Airlines", "NH": "All Nippon Airways",
    "JL": "Japan Airlines", "MM": "Peach", "GK": "Jetstar Japan", "TR": "Scoot", "SQ": "Singapore Airlines", "TG": "Thai Airways",
    "VN": "Vietnam Airlines", "VJ": "VietJet Air", "KE": "Korean Air", "OZ": "Asiana Airlines", "7C": "Jeju Air", "TW": "Trinity Airways",
    "LJ": "Jin Air", "ZE": "Eastar Jet", "BX": "Air Busan", "UA": "United Airlines", "DL": "Delta Air Lines", "AC": "Air Canada",
    "EK": "Emirates", "TK": "Turkish Airlines", "KL": "KLM", "CA": "Air China", "MU": "China Eastern", "CZ": "China Southern",
    "MF": "Xiamen Air", "HO": "Juneyao Air", "3U": "Sichuan Airlines", "PR": "Philippine Airlines", "5J": "Cebu Pacific",
    "Z2": "AirAsia Philippines", "AK": "AirAsia", "D7": "AirAsia X", "FD": "Thai AirAsia", "MH": "Malaysia Airlines", "OD": "Batik Air Malaysia",
    "NX": "Air Macau", "SL": "Thai Lion Air", "VZ": "Thai VietJet Air", "GA": "Garuda Indonesia", "NZ": "Air New Zealand",
    "HU": "Hainan Airlines", "ZH": "Shenzhen Airlines", "SC": "Shandong Airlines", "KY": "Kunming Airlines", "TV": "Tibet Airlines",
    "EU": "Chengdu Airlines", "GJ": "Loong Air", "G5": "China Express", "QW": "Qingdao Airlines", "CN": "Grand China Air", "JD": "Capital Airlines",
    "GS": "Tianjin Airlines", "8L": "Lucky Air", "9C": "Spring Airlines", "IJ": "Spring Japan", "OM": "MIAT Mongolian", "LO": "LOT Polish Airlines",
    "ET": "Ethiopian Airlines", "LH": "Lufthansa", "EY": "Etihad Airways", "QR": "Qatar Airways",
    "HB": "Greater Bay Airlines", "BI": "Royal Brunei Airlines", "9G": "Sun PhuQuoc Airways", "RF": "Aero K", "NU": "Japan Transocean Air",
    "7G": "StarFlyer", "JU": "Air Serbia", "A6": "Air Travel", "BM": "MedSky Airways", "9P": "Fly Jinnah", "ZG": "ZIPAIR", "8B": "TransNusa"]

/// Taiwan Taoyuan's published flight file: Big5 text, one line per marketing flight. No key.
public final class Taoyuan: Provider {
    static let zone = TimeZone(identifier: "Asia/Taipei")!

    public init() {}
    public func fetch(now: Date) async throws -> Schedule {
        let raw = try await download("https://www.taoyuan-airport.com/uploads/flightx/a_flight_v4.txt")
        return Schedule(iata: "TPE", name: "TAIPEI TAOYUAN  TPE", zone: Self.zone, flights: Self.parse(raw), fetched: now)
    }

    static func parse(_ raw: Data) -> [Flight] {
        let big5 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.big5.rawValue)))
        // Decode line by line: one unmappable character must not lose the whole file.
        let lines = raw.split(whereSeparator: { $0 == 10 || $0 == 13 }).map { String(data: $0, encoding: big5) ?? String(decoding: $0, as: UTF8.self) }
        let stamp = format("yyyy/MM/dd HH:mm:ss", zone)
        var groups: [String: [(Flight, Bool)]] = [:], order = [String]()
        for line in lines {
            let c = line.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard c.count >= 20, c[1] == "D", let time = stamp.date(from: "\(c[6]) \(c[7])") else { continue }
            var f = Flight(scheduled: time)
            f.number = c[2] + c[4]
            // Columns 15 and 16 are where the flight goes on to after a stop at 10.
            let on = c[15].isEmpty ? 10 : 15
            func city(_ column: Int) -> String { String(c[column].prefix { $0 != "/" }) }
            f.place = c[on]; f.city = city(on + 1)
            if on == 15 { f.stop = c[10]; f.stopCity = city(11) }
            f.airline = airlineNames[c[2]] ?? c[2]
            f.terminal = "T" + c[0]
            f.gate = c[5]
            f.desk = c[19]
            let at = stamp.date(from: "\(c[8]) \(c[9])").flatMap { abs($0.timeIntervalSince(time)) >= 60 ? $0 : nil }
            let s = c[13].uppercased()
            if s.contains("DEPARTED") { f.status = .departed; f.estimated = at }
            else if s.contains("CANCELLED") { f.status = .cancelled }
            else if let at { f.estimated = at; f.status = at.timeIntervalSince(time) >= 900 ? .delayed : .estimated }
            else if s.contains("DELAY") { f.status = .delayed }
            let key = [c[6], c[7], c[10], c[5], c[0]].joined(separator: "|")
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append((f, !c[14].isEmpty))
        }
        // The operating flight is the line that names an aircraft type, or "-" as long as that is open.
        return order.flatMap { key -> [Flight] in
            let g = groups[key]!, own = g.filter(\.1)
            // Before the gates are known, several aircraft can share a line's time and place. Then nobody says whose the other numbers are.
            return (own.isEmpty ? [g[0]] : g[0].0.gate.isEmpty ? own : [own[0]]).map { main in
                var f = main.0
                if own.count < 2 { f.footnote = g.map(\.0.number).filter { $0 != f.number }.prefix(2).joined(separator: " ") }
                return f
            }
        }
    }
}

/// Any other airport: run a program that prints JSON. See docs/configuration.md for the format.
public struct CommandProvider: Provider {
    struct Output: Decodable {
        struct Item: Decodable {
            let scheduled: Date, estimated: Date?, number: String, place: String
            let city: String?, airline: String?, gate: String?, terminal: String?, desk: String?, status: String?, footnote: String?, via: String?
        }
        let airport: String, name: String?, timezone: String, flights: [Item]
    }
    static let words: [String: Status] = ["scheduled": .scheduled, "estimated": .estimated, "boarding soon": .boardingSoon,
        "boarding": .boarding, "final call": .finalCall, "gate closed": .gateClosed, "departed": .departed, "delayed": .delayed,
        "cancelled": .cancelled]
    let command: [String]

    public func fetch(now: Date) async throws -> Schedule {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = command
        p.standardOutput = pipe
        try p.run()
        let limit = DispatchWorkItem { p.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 60, execute: limit)
        let raw = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        limit.cancel()
        guard p.terminationStatus == 0 else { throw FIDSError("\(command[0]) exited with \(p.terminationStatus)") }
        return try Self.parse(raw, now: now)
    }

    static func parse(_ raw: Data, now: Date) throws -> Schedule {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let o = try d.decode(Output.self, from: raw)
        guard let zone = TimeZone(identifier: o.timezone) else { throw FIDSError("unknown timezone \(o.timezone)") }
        let flights = try o.flights.map { i -> Flight in
            var f = Flight(scheduled: i.scheduled)
            f.estimated = i.estimated == i.scheduled ? nil : i.estimated
            guard let s = words[(i.status ?? "scheduled").lowercased()] else { throw FIDSError("unknown status \"\(i.status ?? "")\"") }
            f.status = s
            f.number = i.number.replacingOccurrences(of: " ", with: "").uppercased()
            f.place = i.place.uppercased(); f.city = i.city ?? f.place; f.airline = i.airline ?? ""
            f.gate = i.gate ?? ""; f.terminal = i.terminal ?? ""; f.desk = i.desk ?? ""; f.footnote = i.footnote ?? ""
            f.stop = i.via ?? ""; f.stopCity = f.stop
            return f
        }
        return Schedule(iata: o.airport.uppercased(), name: (o.name.map { "\($0)  " } ?? "").uppercased() + o.airport.uppercased(), zone: zone, flights: flights, fetched: now)
    }
}

/// Invented flights that exercise every status. The badge labels them DEMO.
public struct Demo: Provider {
    public init() {}
    public func fetch(now: Date) async throws -> Schedule {
        let rows: [(Double, Double, String, String, String, String, String, Status)] = [
            (6, 0, "CX153", "SYD", "Sydney", "62", "Cathay Pacific", .finalCall), (14, 0, "SQ895", "SIN", "Singapore", "41", "Singapore Airlines", .boarding),
            (22, 35, "NH812", "NRT", "Tokyo Narita", "205", "All Nippon Airways", .delayed), (31, 0, "EK383", "DXB", "Dubai", "29", "Emirates", .boardingSoon),
            (40, 0, "UA862", "SFO", "San Francisco", "66", "United Airlines", .scheduled), (48, 0, "LH797", "FRA", "Frankfurt", "33", "Lufthansa", .cancelled),
            (63, 5, "AF185", "CDG", "Paris", "1", "Air France", .estimated), (75, 0, "QF128", "SYD", "Sydney", "18", "Qantas", .scheduled),
            (90, 0, "KE172", "ICN", "Seoul Incheon", "210", "Korean Air", .scheduled), (118, 0, "TG601", "BKK", "Bangkok", "46", "Thai Airways", .scheduled)]
        let start = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 60).rounded(.down) * 60)
        var s = Schedule(iata: "DMO", name: "DEMO AIRPORT", zone: .current, flights: rows.map { r in
            var f = Flight(scheduled: start.addingTimeInterval(r.0 * 60))
            if r.1 > 0 { f.estimated = f.scheduled.addingTimeInterval(r.1 * 60) }
            f.number = r.2; f.place = r.3; f.city = r.4; f.gate = r.5; f.airline = r.6; f.status = r.7; f.terminal = "T1"; f.desk = "B"
            return f
        }, fetched: now)
        s.demo = true
        return s
    }
}
