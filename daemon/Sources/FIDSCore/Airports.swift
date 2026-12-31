import Foundation

/// What a status in words means, as far as it says more than the times do.
func meaning(_ text: String) -> Status? {
    let s = text.lowercased()
    for (word, status) in [("cancel", .cancelled), ("depart", .departed), ("gate close", .gateClosed), ("final call", .finalCall), ("go to gate", .boardingSoon),
                           ("gate open", .boardingSoon), ("boarding soon", .boardingSoon), ("boarding", .boarding), ("delay", .delayed)] as [(String, Status)] where s.contains(word) { return status }
    return nil
}

extension Flight {
    /// A status in words and the time the feed expects now. Without a telling word a quarter of an hour makes a delay.
    mutating func settle(_ text: String, _ at: Date?) {
        estimated = at.flatMap { abs($0.timeIntervalSince(scheduled)) >= 60 ? $0 : nil }
        status = meaning(text) ?? (estimated.map { $0.timeIntervalSince(scheduled) >= 900 ? .delayed : .estimated } ?? .scheduled)
    }
}

/// "NH0815" and "H9 766  A" as people write them: NH815, H9766A.
func flightNumber(_ text: String) -> String {
    let all = text.filter { !$0.isWhitespace }
    return String(all.prefix(2) + all.dropFirst(2).drop { $0 == "0" })
}

/// "SEOUL(ICN)" is Seoul. Some names say too little or too much to be cut like that.
func cityName(_ text: String, _ code: String) -> String {
    if let known = ["EWR": "Newark", "SVO": "Moscow", "VKO": "Moscow", "KTI": "Phnom Penh", "BWN": "Bandar Seri Begawan"][code] { return known }
    let name = text.prefix { !"(（/–".contains($0) }.trimmingCharacters(in: .whitespaces)
    return name == name.uppercased() ? name.capitalized : name
}

/// Counters in the three places the badge has: "D/E", or "F-I" for F, G, H, I and K.
func counters(_ names: [String]) -> String {
    guard names.count > 2, let first = names.first?.unicodeScalars.first?.value else { return names.joined(separator: "/") }
    let row = names.enumerated().prefix { $1.unicodeScalars.first?.value == first + UInt32($0) }.map(\.element)
    return row.count < 2 ? names[0] : row.count == 2 ? row.joined(separator: "/") : "\(row[0])-\(row.last!)"
}

/// Today at the airport, and from the evening on tomorrow's first flights too.
func boardDays(_ now: Date, _ zone: TimeZone) -> [Date] { calendar(zone).component(.hour, from: now) >= 18 ? [now, now.addingTimeInterval(86400)] : [now] }

/// Tokyo Haneda, the two files behind the airport's own flight pages. No key.
public final class Haneda: Provider {
    static let zone = TimeZone(identifier: "Asia/Tokyo")!
    struct File: Decodable { let flight_info: [Entry] }
    struct Entry: Decodable {
        struct Number: Decodable {
            let airline: String, name: String, number: String
            enum CodingKeys: String, CodingKey { case airline = "ＡＬコード", name = "ＡＬ英名称", number = "便名" }
            var short: String { (Haneda.carriers[airline] ?? airline) + number.drop { $0 == "0" } }
        }
        let flights: [Number], place: String, city: String, stop: String, stopCity: String
        let scheduled: String, changed: String, terminal: String, state: [String: String], gate: String, desk: String?
        enum CodingKeys: String, CodingKey {
            case flights = "航空会社", place = "行先地空港コード", city = "行先地空港英名称", stop = "経由地空港コード", stopCity = "経由地空港英名称"
            case scheduled = "定刻", changed = "変更時刻", terminal = "ターミナル区分", state = "備考訳名称", gate = "ゲート番号コード", desk = "チェックインカウンター番号"
        }
    }
    /// The files have three-letter airline codes.
    static let carriers: [String: String] = {
        let words = """
            AAL AA AAR OZ ABL BX ACA AC ADO HD AFR AF AIC AI AIQ FD ALK UL AMU NX AMX AM ANA NH ANZ NZ APJ MM ASA AS AUA OS AWQ QZ AXM AK BAW BA BEL SN BKP PG BTK ID
            CAL CI CBJ JD CCA CA CDC GJ CDG SC CEB 5J CES MU CHH HU CPA CX CQH 9C CRK HX CSC 3U CSH FM CSN CZ CSZ ZH CXA MF DAL DL DKH HO DLH LH ELY LY ESR ZE ETD EY ETH ET
            EVA BR FFM FY FIN AY FJI FJ GCR GS GFA GF GIA GA HAL HA HGB HB HKE UO HVN VN IBE IB ICE FI IGO 6E ITY AZ JAL JL JJA 7C JJP GK JNA LJ JST JQ KAL KE KLM KL KQA KQ
            KZR KC LAN LA LKE 8L LOT LO MAS MH MGL OM MSR MS MXD OD OKA BK OMA WY PAL PR QDA QW QFA QF QTR QR RBA BI RJA RJ SAS SK SFJ 7G SIA SQ SJO IJ SJX JX SKY BC SNJ 6J
            SVA SV SWR LX TAP TP TBA TV TGW TR THA TG THT TN THY TK TLM SL TTW IT TVJ VZ TWB TW TZP ZG UAE EK UAL UA UIA B7 UZB HY VIR VS VJC VJ VOZ VA WJA WS XAX D7
            """.split(whereSeparator: \.isWhitespace).map(String.init)
        return Dictionary(uniqueKeysWithValues: stride(from: 0, to: words.count, by: 2).map { (words[$0], words[$0 + 1]) })
    }()

    public init() {}
    public func fetch(now: Date) async throws -> Schedule {
        @Sendable func file(_ kind: String) async throws -> [Entry] {
            try JSONDecoder().decode(File.self, from: await download("https://tokyo-haneda.com/app_resource/flight/data/\(kind)/hdacfdep.json")).flight_info
        }
        async let abroad = file("int"), home = file("dms")
        return Schedule(iata: "HND", name: "TOKYO HANEDA  HND", zone: Self.zone, flights: Self.parse(try await abroad + home), fetched: now)
    }

    static func parse(_ list: [Entry]) -> [Flight] {
        let stamp = format("yyyy/MM/dd HH:mm:ss", zone)
        return list.compactMap { e in
            guard let first = e.flights.first, let time = stamp.date(from: e.scheduled) else { return nil }
            var f = Flight(scheduled: time)
            f.number = first.short
            f.airline = airlineNames[String(f.number.prefix(2))] ?? cityName(first.name, "")
            f.place = e.place == "SPK" ? "CTS" : e.place                 // Sapporo comes with the code of the city
            f.city = cityName(e.city, f.place)
            f.stop = e.stop; f.stopCity = e.stop.isEmpty ? "" : cityName(e.stopCity, e.stop)
            f.gate = String(e.gate.drop { $0 == "0" })
            f.terminal = e.terminal.isEmpty ? "" : "T" + e.terminal
            f.desk = counters((e.desk ?? "").components(separatedBy: "/"))
            f.footnote = e.flights.dropFirst().prefix(2).map(\.short).joined(separator: " ")
            f.settle(e.state["en"] ?? "", stamp.date(from: e.changed))
            return f
        }
    }
}

/// Tokyo Narita, the search behind the airport's own flight pages. No key.
public final class Narita: Provider {
    static let zone = TimeZone(identifier: "Asia/Tokyo")!
    struct Answer: Decodable { struct Page: Decodable { let data: [Entry] }; let flights: Page }
    struct Entry: Decodable {
        struct Airline: Decodable { let code: String?, name: String?; enum CodingKeys: String, CodingKey { case code = "2LetterCode", name } }
        struct Airport: Decodable {
            struct Name: Decodable { let code: String, name: String?; enum CodingKeys: String, CodingKey { case code = "3LetterCode", name } }
            let original: Name
        }
        struct Gate: Decodable { let gateNo: String? }
        struct State: Decodable { let status: String? }
        struct Desks: Decodable { struct Desk: Decodable { let name: String? }; let nameOfCheckInOrArrival: [Desk]?, changeNameOfCheckInOrArrival: [Desk]? }
        struct Share: Decodable { let codeShareNo: String }
        let flightCode: String, airline: Airline, airport: Airport, date: String, scheduledTime: String, changeScheduledTime: String?
        let terminalKey: String?, gate: [Gate]?, status: State?, checkInCounterOrArrivalLobby: Desks?, codeShare: [Share]?
    }

    public init() {}
    public func fetch(now: Date) async throws -> Schedule {
        let day = format("yyyy-MM-dd", Self.zone)
        let flights = try await withThrowingTaskGroup(of: [Entry].self) { group in
            for date in boardDays(now, Self.zone).map(day.string) {
                for kind in ["I", "D"] {
                    group.addTask {
                        // Without a time of day the answer begins at the present one, also for tomorrow.
                        let raw = try await download("https://www.narita-airport.jp/api/bff/searchFlight/?locale=en&domInter=\(kind)&flightDepArr=D&date=\(date)&time=00:00&page=0&size=500")
                        return try JSONDecoder().decode(Answer.self, from: raw).flights.data
                    }
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }
        return Schedule(iata: "NRT", name: "TOKYO NARITA  NRT", zone: Self.zone, flights: Self.parse(flights), fetched: now)
    }

    static func parse(_ list: [Entry]) -> [Flight] {
        let stamp = format("yyyy-MM-dd HH:mm", zone)
        return list.compactMap { e in
            guard let time = stamp.date(from: "\(e.date) \(e.scheduledTime)") else { return nil }
            var f = Flight(scheduled: time)
            f.number = flightNumber(e.flightCode)
            f.airline = airlineNames[String(f.number.prefix(2))] ?? cityName(e.airline.name ?? "", "")
            f.place = e.airport.original.code
            f.city = cityName(e.airport.original.name ?? f.place, f.place)
            f.gate = e.gate?.first?.gateNo ?? ""
            f.terminal = e.terminalKey ?? ""
            let desks = [e.checkInCounterOrArrivalLobby?.changeNameOfCheckInOrArrival, e.checkInCounterOrArrivalLobby?.nameOfCheckInOrArrival]
            f.desk = counters(desks.compactMap { $0 }.first { !$0.isEmpty }?.compactMap(\.name) ?? [])
            f.footnote = (e.codeShare ?? []).prefix(2).map { flightNumber($0.codeShareNo) }.joined(separator: " ")
            var at = stamp.date(from: "\(e.date) \(e.changeScheduledTime ?? "")")
            if let a = at, a.timeIntervalSince(time) < -43200 { at = a.addingTimeInterval(86400) }    // 23:50, now 00:20
            f.settle(e.status?.status ?? "", at)
            return f
        }
    }
}

/// Dubai International, the file behind the airport's own flight pages. No key.
public final class Dubai: Provider {
    static let zone = TimeZone(identifier: "Asia/Dubai")!
    struct File: Decodable { let Flights: [Entry] }
    struct Entry: Decodable {
        let flightNumber: String, airlineCode_iata: String?, airlineName: String?, arrivalDepartureFlag: String, homePort: String
        let destination_iata: String?, destinationName: String?, via_iata: String?, viaName: String?
        let aircraftTerminal: String?, gateNumber: String?, flightStatus: String?, jointFlightNumber: String?
        let scheduledoffblockTime: String?, estimatedOffBlockTime: String?, actualOffBlockTime: String?
    }

    public init() {}
    public func fetch(now: Date) async throws -> Schedule {
        let raw = try await download("https://dubaiairports.ae/docs/passengerslibraries/flights-library/flights-data.json")
        return Schedule(iata: "DXB", name: "DUBAI  DXB", zone: Self.zone, flights: Self.parse(try JSONDecoder().decode(File.self, from: raw).Flights), fetched: now)
    }

    static func parse(_ list: [Entry]) -> [Flight] {
        let stamp = format("yyyy-MM-dd'T'HH:mm:ss'Z'", zone)             // the Z is wrong, it is the time in Dubai
        return list.compactMap { e in
            guard e.arrivalDepartureFlag == "D", e.homePort == "DXB", let place = e.destination_iata, let time = e.scheduledoffblockTime.flatMap(stamp.date) else { return nil }
            var f = Flight(scheduled: time)
            f.number = FIDSCore.flightNumber(e.flightNumber)
            f.airline = e.airlineCode_iata.flatMap { airlineNames[$0] } ?? e.airlineName ?? ""
            f.place = place; f.city = cityName(e.destinationName ?? place, place)
            f.stop = e.via_iata ?? ""; f.stopCity = f.stop.isEmpty ? "" : cityName(e.viaName ?? f.stop, f.stop)
            f.gate = e.gateNumber ?? ""
            f.terminal = e.aircraftTerminal.map { "T" + $0 } ?? ""
            f.footnote = (e.jointFlightNumber ?? "").split(separator: "\t").prefix(2).map { FIDSCore.flightNumber(String($0)) }.joined(separator: " ")
            f.settle(e.flightStatus ?? "", (e.actualOffBlockTime ?? e.estimatedOffBlockTime).flatMap(stamp.date))
            return f
        }
    }
}

/// Oslo, from the open data of Avinor. No key, but its name has to be with the flights.
public final class Oslo: Provider {
    static let zone = TimeZone(identifier: "Europe/Oslo")!
    static let base = "https://asrv.avinor.no/"
    private static var names: [String: [String: String]] = [:]

    public init() {}
    public func fetch(now: Date) async throws -> Schedule {
        let raw = try await download(Self.base + "XmlFeed/v1.0?airport=OSL&TimeFrom=1&TimeTo=24&direction=D")
        let cities = await Self.lookup("airportName"), airlines = await Self.lookup("airlineName")
        var s = Schedule(iata: "OSL", name: "OSLO  OSL", zone: Self.zone, flights: try Self.parse(raw, cities: cities, airlines: airlines), fetched: now)
        s.source = "Flight data from Avinor, https://www.avinor.no"
        return s
    }

    static func nodes(_ raw: Data, _ path: String) throws -> [XMLElement] {
        try XMLDocument(data: raw, options: .nodeLoadExternalEntitiesNever).nodes(forXPath: path).compactMap { $0 as? XMLElement }
    }

    /// Names are a nicety: a failed lookup leaves the codes on the board.
    static func lookup(_ kind: String) async -> [String: String] {
        if let known = names[kind] { return known }
        guard let raw = try? await download(base + kind + "s/v1.0"), let list = try? nodes(raw, "//\(kind)") else { return [:] }
        let map = Dictionary(list.compactMap { n in n.attribute(forName: "code")?.stringValue.flatMap { code in n.attribute(forName: "name")?.stringValue.map { (code, $0) } } }, uniquingKeysWith: { a, _ in a })
        names[kind] = map
        return map
    }

    static func parse(_ raw: Data, cities: [String: String], airlines: [String: String]) throws -> [Flight] {
        let stamp = format("yyyy-MM-dd'T'HH:mm:ss'Z'", TimeZone(identifier: "UTC")!)
        return try nodes(raw, "//flight").compactMap { n in
            func text(_ name: String) -> String { n.elements(forName: name).first?.stringValue ?? "" }
            func city(_ code: String) -> String { code.isEmpty ? "" : cityName(cities[code] ?? code, code) }
            guard text("arr_dep") == "D", let time = stamp.date(from: text("schedule_time")) else { return nil }
            var f = Flight(scheduled: time), way = text("via_airport").split(separator: ",").map(String.init) + [text("airport")]
            if way.count > 1, way.last == "OSL" { way.removeLast() }     // a round trip: its last stop is where it goes
            f.number = flightNumber(text("flight_id"))
            f.airline = airlineNames[text("airline")] ?? airlines[text("airline")] ?? text("airline")
            f.place = way.last!; f.city = city(f.place)
            if way.count > 1 { f.stop = way[0]; f.stopCity = city(f.stop) }
            f.gate = text("gate"); f.desk = text("check_in")
            f.footnote = "DATA FROM AVINOR"                              // all the badge has room for
            let state = n.elements(forName: "status").first, code = state?.attribute(forName: "code")?.stringValue ?? ""
            f.settle(["D": "departed", "C": "cancelled"][code] ?? (text("delayed") == "Y" ? "delayed" : ""), state?.attribute(forName: "time")?.stringValue.flatMap(stamp.date))
            return f
        }
    }
}
