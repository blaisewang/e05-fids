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
        struct Aircraft: Decodable { let model: String? }
        let number: String, status: String?, codeshareStatus: String?
        let departure: Leg, arrival: Leg, airline: Airline?, aircraft: Aircraft?

        var minute: String { departure.scheduledTime?.utc ?? "" }
        var gate: String { departure.gate.map { "\(departure.terminal ?? "")|\($0)" } ?? "" }
        /// Some numbers come with the airline's three letters.
        var short: String {
            let bare = number.replacingOccurrences(of: " ", with: ""), long = ["APZ": "YP", "HGB": "HB", "VAG": "VU"]
            return long[String(bare.prefix(3))].map { $0 + bare.dropFirst(3) } ?? bare
        }
        /// Of several numbers for one aircraft, its own has the most details and usually the lowest number.
        var rank: (Int, Int) {
            (-[departure.gate, departure.terminal, arrival.terminal].compactMap { $0 }.count, Int(short.dropFirst(2).prefix(while: \.isNumber)) ?? .max)
        }
        /// Two at one gate are one aircraft. Without a gate, two at the same minute are two, unless they are
        /// of one type and only the other one knows its terminal, here or at the other end.
        func same(as o: Entry) -> Bool {
            if !gate.isEmpty { return o.gate == gate }
            guard o.aircraft?.model == aircraft?.model else { return false }
            return o.gate.isEmpty && arrival.terminal == nil && o.arrival.terminal != nil || aircraft != nil && departure.terminal == nil && o.departure.terminal != nil
        }
        /// How surely this is a flight of its own and not a number sold on another one. Often the feed
        /// does not say, but then the flight itself has more details.
        var weight: Int {
            switch codeshareStatus {
            case "IsOperator": return 3
            case "IsCodeshared": return 0
            default: return 1 + (arrival.airport?.iata == nil ? 0 : 1) + (aircraft == nil ? 0 : 1)
            }
        }
    }
    /// The feed names some cities after the district the airport stands in.
    static let cities = ["XIY": "Xi'an", "DLU": "Dali", "DYG": "Zhangjiajie", "MFM": "Macau", "GMP": "Seoul", "TXN": "Huangshan",
        "UBN": "Ulaanbaatar", "LED": "St Petersburg", "HND": "Tokyo Haneda", "NRT": "Tokyo Narita", "TEN": "Tongren"]

    /// Destinations often come by name only, without their code, and in several spellings: "Syamyn" is
    /// Xiamen. Some even belong to another place that once had the code, like "Ba" for Bijie.
    /// The first name of each is the one to show.
    static let names: [String: [String]] = Dictionary(uniqueKeysWithValues: """
        PEK Beijing Capital|Beijingshoudu, PKX Beijing Daxing|Beijingdaxing, PVG Shanghai Pudong, SHA Shanghai Hongqiao, TSN Tianjin, SJW Shijiazhuang, TYN Taiyuan|Tayyuan, YCU Yuncheng|Yunchen, LLV Luliang|Lyuylyan
        HET Hohhot, NZH Manzhouli|Manchzhouli, YIE Arxan|Arshan, SHE Shenyang, DLC Dalian, CGQ Changchun, NBS Changbaishan|Bayshan, HRB Harbin, DQA Daqing|Datsin, JMU Jiamusi
        NKG Nanjing, WUX Wuxi, CZX Changzhou, NTG Nantong, XUZ Xuzhou, HIA Huai'an|Khuayan, YTY Yangzhou|Yanchzhou|Yangzhou Taizhou, HGH Hangzhou, NGB Ningbo|Ningbo Qingdao, WNZ Wenzhou|Venchzhou, YIW Yiwu|Iu
        HYN Taizhou, JNH Jiaxing|Jiaxing Nanhu|Tszyasin, JUZ Quzhou|Tsyuychzhou, HFE Hefei, BZJ Bozhou|Bochzhou, FOC Fuzhou, XMN Xiamen|Syamyn, JJN Jinjiang|Tszintszyan, KHN Nanchang, KOW Ganzhou|Ganchzhou
        TNA Jinan, TAO Qingdao, YNT Yantai, LYI Linyi, HZA Heze|Khetsze, CGO Zhengzhou, WUH Wuhan, YIH Yichang, XFN Xiangyang, CSX Changsha, CAN Guangzhou, SZX Shenzhen, ZUH Zhuhai, SWA Shantou, ZHA Zhanjiang, HUZ Huizhou
        NNG Nanning, KWL Guilin|Guylin, BHY Beihai|Beykhay, YLX Yulin Guangxi|Long-Poynt, HAK Haikou, SYX Sanya, CKG Chongqing, LZO Luzhou, MIG Mianyang, YBP Yibin, XIC Xichang, NAO Nanchong, DZH Dazhou|Dazhou Airport
        KGT Kangding|Kandin, DCY Daocheng|Daochen, KWE Guiyang, TEN Tongren|Shangvan, BFJ Bijie|Ba, KMG Kunming, LJG Lijiang, DLU Dali, JHG Xishuangbanna, LUM Mangshi|Dekhong Mangshi, BSD Baoshan, NLH Lugu Lake|Ninlan (Lugukhu), WNH Wenshan|Venshan
        LXA Lhasa, RKZ Shigatse|Shigadze, LGZ Lhuntse|Legizamo, XIY Xi'an, LHW Lanzhou, JGN Jiayuguan|Jiayuguan City, XNN Xining, INC Yinchuan, URC Urumqi|Urumchi|Ürümqi, KHG Kashgar, HTN Hotan, AKU Aksu|Aqsū, AAT Altay, YIN Yining|Inin
        HMI Hami|Kumul, TLQ Turpan|Turfan, TWC Tumxuk|Tumshuk, BPL Bole|Boro-Tala, HKG Hong Kong|Hongkong, MFM Macau, TPE Taipei|Taybey, ICN Seoul Incheon|Incheon|Seoul-si, FSZ Shizuoka, YGJ Yonago, MMJ Matsumoto, IWK Iwakuni
        SGN Ho Chi Minh City|Hochiminh City, HAN Hanoi, VTE Vientiane, KTI Phnom Penh|Kratie, BKI Kota Kinabalu, BWN Brunei, MAA Chennai|Chennay, GOX Goa|Goa - GOX, ALA Almaty, FRU Bishkek, KJA Krasnoyarsk, SVO Moscow|Sheremetyevo
        GYD Baku, TBS Tbilisi, EVN Yerevan, DOH Doha, EBL Erbil, IST Istanbul, SSH Sharm el-Sheikh|Sharm El Sheikh, JNB Johannesburg, EBB Entebbe, HRE Harare, DJE Djerba|Dzherba, BVC Boa Vista, SID Sal|Sal Island
        BOD Bordeaux, BSL Basel|Basel/Mulhouse, TRN Turin, VRN Verona|Villafranca Airport, MLA Malta, LPA Gran Canaria|Las Palmas, ENF Enontekio, KVO Kraljevo, CUN Cancun, MBJ Montego Bay, LRM La Romana, PVU Provo, JQF Concord, AVP Scranton, YXT Terrace|Terreys
        MCY Sunshine Coast, AVV Avalon, DRW Darwin, THD Thanh Hoa|Tkhankhoa, TAG Tagbilaran|City of Tagbilaran, DEL Delhi|Deli, HBE Alexandria
        """.split(whereSeparator: { ",\n".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        .map { (String($0.prefix(3)), $0.dropFirst(4).split(separator: "|").map(String.init)) })
    static let codes = Dictionary(uniqueKeysWithValues: names.flatMap { code, all in all.map { ($0, code) } })

    /// The code of every destination. Another flight there may tell, best one at the same minute, or else the names above.
    static func places(_ list: [Entry]) -> (Entry) -> String? {
        var now: [String: Set<String>] = [:], ever: [String: [String: Int]] = [:]
        // Flights with a stop at Tongren have its code, but the name of the place where they end.
        func known(_ to: Entry.Airport?) -> String? { to?.iata == "TEN" ? to?.name.flatMap { codes[$0] } ?? "TEN" : to?.iata }
        for e in list {
            guard let name = e.arrival.airport?.name, let code = known(e.arrival.airport) else { continue }
            now[e.minute + name, default: []].insert(code)
            ever[name, default: [:]][code, default: 0] += 1
        }
        return { e in
            guard let to = e.arrival.airport else { return nil }
            if let code = known(to) { return code }
            guard let name = to.name else { return nil }
            if let same = now[e.minute + name], same.count == 1 { return same.first }
            return ever[name]?.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key ?? codes[name]
        }
    }

    /// One aircraft is listed once per number sold on it, and sometimes twice.
    static func parse(_ raw: Data, airport: String, now: Date) throws -> Schedule {
        let list = (try JSONDecoder().decode(Answer.self, from: raw).departures ?? []).filter { $0.departure.scheduledTime != nil }
        let place = places(list)
        var groups: [String: [Entry]] = [:], order = [String]()
        for e in list {
            let to = place(e)
            if to == nil, e.weight == 0 { continue }        // the flight itself is there as well, with its destination
            let key = e.minute + (to ?? e.arrival.airport?.name ?? "")
            if groups[key] == nil { order.append(key) }
            if let i = groups[key]?.firstIndex(where: { $0.short == e.short }) {
                if groups[key]![i].gate.isEmpty { groups[key]![i] = e }
            } else { groups[key, default: []].append(e) }
        }
        var flights = [Flight]()
        for key in order {
            let group = groups[key]!, top = group.map(\.weight).max()!
            var real = [Entry]()
            for e in group.filter({ $0.weight == top }).sorted(by: { $0.rank < $1.rank }) where !(top == 0 && !real.isEmpty) && !real.contains(where: e.same) { real.append(e) }
            for e in real {
                guard let time = Self.minute.date(from: e.minute) else { continue }
                var f = Flight(scheduled: time)
                f.number = e.short
                f.place = place(e) ?? "---"
                let name = e.arrival.airport?.name.flatMap { $0 == "Unknown" ? nil : $0 }
                f.city = cities[f.place] ?? (e.arrival.airport?.iata == nil ? names[f.place]?.first : nil) ?? name ?? f.place
                f.airline = airlineNames[e.airline?.iata ?? String(f.number.prefix(2))]
                    ?? (e.airline?.name ?? "").split(separator: " ").joined(separator: " ")
                f.gate = e.departure.gate ?? ""
                f.terminal = e.departure.terminal.map { $0.first?.isNumber == true ? "T\($0)" : $0 } ?? ""
                f.desk = desk(e.departure.checkInDesk ?? "")
                // With several aircraft the shared numbers belong to the one at their gate, or cannot be told apart.
                let shares = group.filter { s in !real.contains { $0.short == s.short } && (real.count == 1 || !s.gate.isEmpty && s.gate == e.gate) }.prefix(2)
                // The free plan asks for a visible credit.
                f.footnote = shares.isEmpty ? "DATA AERODATABOX" : shares.map(\.short).joined(separator: " ")
                if let stop = e.arrival.airport?.iata, stop != f.place { f.stop = stop; f.stopCity = names[stop]?.first ?? stop }
                let at = e.departure.revisedTime.flatMap { Self.minute.date(from: $0.utc) }.flatMap { $0 == time ? nil : $0 }
                f.status = status(e.status ?? "", late: at.map { $0.timeIntervalSince(time) })
                f.estimated = f.status == .cancelled ? nil : at
                flights.append(f)
            }
        }
        let zone = xinjiang.contains(airport) ? HongKong.zone : list.first?.departure.scheduledTime.flatMap { offset($0.local) } ?? .current
        return Schedule(iata: airport, name: airport, zone: zone, flights: flights, fetched: now)
    }

    static let minute = format("yyyy-MM-dd HH:mm'Z'", TimeZone(identifier: "UTC")!)
    /// Timetables in Xinjiang are in Beijing time, the feed is two hours behind.
    static let xinjiang = Set("URC KHG YIN KRL AKU HTN HMI AAT KRY KJI TLQ KCA BPL TCG NLT FYN IQM SHF QSZ RQA TWC YTW ACF ZFL HQL JBK DHH LTJ HJB".split(separator: " ").map(String.init))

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
