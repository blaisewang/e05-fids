import CBadge
@testable import FIDSCore
import Foundation

func expect(_ ok: Bool, _ what: String, line: Int = #line) { if !ok { print("FAIL line \(line): \(what)"); exit(1) } }
func equal<T: Equatable>(_ a: T, _ b: T, line: Int = #line) { if a != b { print("FAIL line \(line): \(a) != \(b)"); exit(1) } }

func feed(_ d: Data) -> [(command: UInt8, body: Data)] {
    var out = [UInt8](repeating: 0, count: 1024), p = Wire.Parser()
    let n = [UInt8](d).withUnsafeBufferPointer { sim_feed($0.baseAddress, UInt32($0.count), &out, 1024) }
    return p.feed(Data(out.prefix(Int(n))))
}
func reset() { sim_reset(); let hello = feed(Wire.frame(Wire.Command.hello))[0].body; equal([UInt8](hello.prefix(3)), [2, 30, 15]); equal(Wire.font(hello: hello), badgeFont); equal(Wire.longest(hello: hello), 7) }
/// Uploads through the firmware's receiver the way Link does. Returns the commit code.
func deliver(_ payload: Data, packet: Int = 244, damage: Bool = false) -> UInt8 {
    var last: (command: UInt8, body: Data)?
    var frames = Wire.upload(payload, chunk: packet - 8)
    if damage { frames[frames.count - 1] = Wire.frame(Wire.Command.commit, Data(count: 4)) }
    for f in frames {
        for at in stride(from: 0, to: f.count, by: packet) { for r in feed(Data(f[at..<min(at + packet, f.count)])) { last = r } }
    }
    guard let last, last.command == Wire.Command.commit else { return 255 }
    return last.body.first!
}
func row(_ i: Int) -> [String] {
    var c = [CChar](repeating: 0, count: 256)
    sim_row(Int32(i), &c, 256)
    return String(cString: c).components(separatedBy: "|")
}
func text(_ s: String, _ n: Int) -> String { var d = Data(); d.field(s, n); equal(d.count, n); return String(decoding: d.prefix { $0 != 0 }, as: UTF8.self) }

if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "live" {
    // Real downloads, through the firmware's parser and renderer, to PPM pictures.
    let named = Array(CommandLine.arguments.dropFirst(3))      // "aerodatabox" spends one call of the RapidAPI quota
    for provider in named.isEmpty ? ["hkg", "tpe", "hnd", "nrt", "dxb", "osl"] : named {
        var c = Config(); c.provider = provider; c.language = "zh"
        let now = Date(), s = try await makeProvider(c).fetch(now: now)
        reset()
        let payload = s.payload(c, now: now)
        equal(deliver(payload), 0)
        equal(Int(sim_flights()), s.current(c, now: now).count)
        print("\(provider): \(s.flights.count) listed, \(sim_flights()) on the badge, \(payload.count) bytes, first \(sim_flights() > 0 ? row(0).joined(separator: "|") : "-")")
        let plain = s.flights.map { ($0, $0.inChinese()) }
        let missing = Set(plain.filter { $0.city == $1.city }.map(\.0.place) + plain.filter { !$0.stop.isEmpty && $0.stopCity == $1.stopCity }.map(\.0.stop))
        print("  no Chinese name: \(missing.sorted()), \(Set(plain.filter { $0.airline == $1.airline }.map { "\($0.0.number.prefix(2)) \($0.0.airline)" }).sorted())")
        for r in sim_flights() > 0 ? [-1, 0, 3] : [-1] {
            var px = [UInt16](repeating: 0, count: 360 * 360)
            sim_render(Int32(r), &px)
            var ppm = Data("P6 360 360 255\n".utf8)
            for v in px { ppm.append(contentsOf: [UInt8(Int(v >> 11) * 255 / 31), UInt8(Int(v >> 5 & 63) * 255 / 63), UInt8(Int(v & 31) * 255 / 31)]) }
            try ppm.write(to: URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent("live-\(provider)-\(r + 1).ppm"))
        }
    }
    exit(0)
}

// Text fields
equal(text("Zürich", 24), "Zurich"); equal(text("São Paulo", 24), "Sao Paulo")
equal(text("Ho Chi Minh City International", 24), "Ho Chi Minh City"); equal(text("ABCDEFGHIJ", 5), "ABCDE"); equal(text("", 4), ""); equal(text("東京\n", 24).isEmpty, false)

// Hong Kong feed: every status wording seen live
let hkg = """
[{"date":"2026-12-29","arrival":false,"cargo":false,"list":[
{"time":"08:30","flight":[{"no":"CX 564","airline":"CPA"},{"no":"JL 7054","airline":"JAL"}],"status":"Dep 08:39","statusCode":null,"destination":["TPE","KIX"],"terminal":"T1","aisle":"E","gate":"65"},
{"time":"23:50","flight":[{"no":"SQ 899","airline":"SIA"}],"status":"Est at 00:20 (30/12/2026)","statusCode":null,"destination":["SIN"],"terminal":"T1","aisle":"A","gate":"41"},
{"time":"20:00","flight":[{"no":"UO 1","airline":"HKE"},{"no":"CX 2","airline":"CPA"},{"no":"QR 3","airline":"QTR"},{"no":"BA 4","airline":"BAW"}],"status":"Est at 20:05","statusCode":null,"destination":["NRT"],"terminal":"T2","aisle":"R","gate":"201"},
{"time":"20:10","flight":[{"no":"EK 383","airline":"UAE"}],"status":"Final Call","statusCode":null,"destination":["DXB"],"terminal":"T1","aisle":"J","gate":"29"},
{"time":"20:20","flight":[{"no":"LH 797","airline":"DLH"}],"status":"Cancelled","statusCode":null,"destination":["FRA"],"terminal":"T1","aisle":"E","gate":null},
{"time":"20:20","flight":[{"no":"AF 185","airline":"AFR"}],"status":"Boarding Soon","statusCode":null,"destination":["CDG"],"terminal":"T1","aisle":"G","gate":"1"},
{"time":"20:20","flight":[{"no":"QF 128","airline":"QFA"}],"status":null,"statusCode":null,"destination":["SYD"],"terminal":"T1","aisle":"G","gate":""}]}]
"""
let days = try JSONDecoder().decode([HongKong.Day].self, from: Data(hkg.utf8))
let flights = HongKong.parse(days + days, cities: ["SIN": "Singapore/SIN"], airlines: ["SIA": "Singapore Airlines"])
equal(flights.count, 7)
equal(flights.map(\.status), [.departed, .delayed, .estimated, .finalCall, .cancelled, .boardingSoon, .scheduled])
equal(flights[0].place, "KIX"); equal([flights[0].stop, flights[0].footnote], ["TPE", "JL7054"]); equal(flights[2].footnote, "CX2 QR3")
equal(flights[1].estimated!.timeIntervalSince(flights[1].scheduled), 1800); equal(flights[1].city, "Singapore"); equal(flights[3].city, "DXB")

// Taoyuan: Big5, code shares folded onto the operating flight
let big5 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.big5.rawValue)))
let tpe = """
2,D,AA,美國航空              ,8366,D12,2026/12/28,00:05:00,2026/12/28,00:25:15,SFO,San Francisco,舊金山,出發DEPARTED           ,        ,,,,   ,9   
2,D,JX,星宇航空              ,  12,D12,2026/12/28,00:05:00,2026/12/28,00:25:15,SFO,San Francisco/Intl,舊金山,出發DEPARTED           ,A350-100,,,,   ,9   
1,D,CI,中華航空              , 100, D5,2026/12/28,09:00:00,2026/12/28,09:40:00,NRT,Tokyo-Narita,東京成田,時間更改SCHEDULE CHANGE,A350-900,,,,   ,6   
2,D,CI,中華航空              , 116,   ,2026/12/29,16:25:00,2026/12/29,16:25:00,FUK,Fukuoka,福岡,,-,,,,   ,3   
2,D,JL,日本航空              ,5128,   ,2026/12/29,16:25:00,2026/12/29,16:25:00,FUK,Fukuoka,福岡,,,,,,   ,3   
2,D,BR,長榮航空              , 102,   ,2026/12/29,16:25:00,2026/12/29,16:25:00,FUK,Fukuoka,福岡,,-,,,,   ,6   
2,D,CI,中華航空              , 128,   ,2026/12/29,16:30:00,2026/12/29,16:30:00,KIX,Osaka,大阪,,-,,,,   ,3   
2,D,JL,日本航空              ,5130,   ,2026/12/29,16:30:00,2026/12/29,16:30:00,KIX,Osaka,大阪,,,,,,   ,3   
2,D,BR,長榮航空              ,  67, C6,2026/12/28,09:05:00,2026/12/28,09:05:00,BKK,Bangkok/Suvarnabhumi,曼谷/蘇凡納布,準時ON TIME,B777-300,LHR,London/Heathrow,倫敦,   ,6   
2,D,TG,泰國航空              ,6303, C6,2026/12/28,09:05:00,2026/12/28,09:05:00,BKK,Bangkok/Suvarnabhumi,曼谷/蘇凡納布,準時ON TIME,        ,LHR,London/Heathrow,倫敦,   ,6   
1,A,Z2,菲亞航                , 128, A9,2026/12/28,00:00:00,2026/12/28,00:21:20,MNL,Manila,馬尼拉,已到ARRIVED            ,A320-216,,,,03 ,    
"""
let raw = tpe.data(using: big5)!, out = Taoyuan.parse(raw)
equal(out.map(\.number), ["JX12", "CI100", "CI116", "BR102", "CI128", "BR67"]); equal(out[2...4].map(\.footnote), ["", "", "JL5130"]); equal(out[0].footnote, "AA8366"); equal(out[0].city, "San Francisco");  // arrival lines are skipped
 equal(out[1].status, .delayed); equal(out[1].airline, "China Airlines")
equal([out[5].place, out[5].city, out[5].stop, out[5].stopCity, out[5].footnote], ["LHR", "London", "BKK", "Bangkok", "TG6303"])       // where it ends, and the stop on the way
equal([out[5].inChinese().city, out[5].inChinese().stopCity, out[5].inChinese([]).stopCity], ["伦敦", "曼谷", "Bangkok"])

// Numbers, names and counters as the four feeds below write them
equal(["NH0815", "H9 766  A", "FYC728", "U6 802"].map(flightNumber), ["NH815", "H9766A", "FYC728", "U6802"])
equal([cityName("SEOUL（INCHEON）", "ICN"), cityName(" Moscow (Vnukovo)", "VKO"), cityName("NEWYORK/NEWARK", "EWR"), cityName("Hagi/Iwami", "IWJ")], ["Seoul", "Moscow", "Newark", "Hagi"])
equal([[""], ["D"], ["D", "E"], ["C", "D", "E"], ["F", "G", "H", "I", "K"], ["A", "B", "D"], ["A", "C", "D"]].map(counters), ["", "D", "D/E", "C-E", "F-I", "A/B", "A"])
let evening = ISO8601DateFormatter().date(from: "2026-12-31T09:00:00Z")!
equal([boardDays(evening, Haneda.zone).count, boardDays(evening, Dubai.zone).count], [2, 1])
func clock(_ d: Date?, _ zone: TimeZone) -> String { d.map(format("dd HH:mm", zone).string) ?? "-" }
func brief(_ list: [Flight], _ zone: TimeZone) -> [String] { list.map { "\($0.number) \($0.place) \(clock($0.scheduled, zone)) \(clock($0.estimated, zone)) \($0.status) \($0.terminal) \($0.gate) \($0.desk)|\($0.footnote)|\($0.stop)" } }

// Haneda: three-letter airline codes, the city code of Sapporo, gates with leading zeros
func haneda(_ flights: String, _ place: String, _ city: String, _ time: String, _ changed: String, _ state: String, _ gate: String, _ desk: String) -> String {
    let codes = flights.split(separator: " ").map { #"{"ＡＬコード":"\#($0.prefix(3))","ＡＬ和名称":"","ＡＬ英名称":"SOME AIRLINES","便名":"\#($0.dropFirst(3))"}"# }.joined(separator: ",")
    return #"{"航空会社":[\#(codes)],"行先地空港コード":"\#(place)","行先地空港英名称":"\#(city)","経由地空港コード":"","経由地空港英名称":"","定刻":"2026/12/31 \#(time):00","変更時刻":"\#(changed)","ターミナル区分":"3","備考訳名称":{"en":"\#(state)"},"ゲート番号コード":"\#(gate)"\#(desk)}"#
}
let hnd = [haneda("ANA0110 SIA5916 THA6096 UAL7910", "JFK", "NEW YORK(JFK)", "11:35", "2026/12/31 11:34:00", "Departed", "108B", #","チェックインカウンター番号":"P/Q/R/T""#),
           haneda("SKY0717", "SPK", "Sapporo", "17:15", "2026/12/31 17:25:00", "Delayed", "019", ""), haneda("JAL0025", "PEK", "BEIJING CAPITAL", "17:00", "2026/12/31 20:45:00", "Check In", "", ""),
           haneda("DAL0008", "HNL", "HONOLULU", "20:00", "2026/12/31 19:50:00", "", "", ""), haneda("ZZZ0012", "ITM", "Osaka", "23:00", "", "Now Boarding", "", ""), haneda("CCA0168", "PEK", "BEIJING CAPITAL", "23:10", "", "Canceled", "", "")]
let tokyo = Haneda.parse(try JSONDecoder().decode(Haneda.File.self, from: Data(#"{"flight_info":[\#(hnd.joined(separator: ","))]}"#.utf8)).flight_info)
equal(brief(tokyo, Haneda.zone), ["NH110 JFK 31 11:35 31 11:34 departed T3 108B P-R|SQ5916 TG6096|", "BC717 CTS 31 17:15 31 17:25 delayed T3 19 ||", "JL25 PEK 31 17:00 31 20:45 delayed T3  ||",
                                   "DL8 HNL 31 20:00 31 19:50 estimated T3  ||", "ZZZ12 ITM 31 23:00 - boarding T3  ||", "CA168 PEK 31 23:10 - cancelled T3  ||"])
equal([tokyo[0].city, tokyo[0].airline, tokyo[4].airline, tokyo[1].inChinese().city], ["New York", "All Nippon Airways", "Some Airlines", "札幌"])

// Narita: a change past midnight, moved counters, and an answer without the fields that come later
let nrt = """
{"flights":{"hasNextPage":false,"data":[
{"flightCode":"NH0815","airline":{"2LetterCode":"NH","name":"ANA"},"date":"2026-12-31","scheduledTime":"23:50","changeScheduledTime":"00:20","airport":{"original":{"3LetterCode":"ICN","name":"SEOUL（INCHEON）"}},"terminalKey":"T1","gate":[{"gateNo":"22"}],"status":{"status":"NEW TIME"},"checkInCounterOrArrivalLobby":{"nameOfCheckInOrArrival":[{"name":"D"}],"changeNameOfCheckInOrArrival":[{"name":"D"},{"name":"E"}]},"codeShare":[{"codeShareNo":"JL5203"},{"codeShareNo":"DL0788"},{"codeShareNo":"AF1"}]},
{"flightCode":"TR0875","airline":{"2LetterCode":"TR","name":"SCOOT"},"date":"2026-12-31","scheduledTime":"18:00","changeScheduledTime":"","airport":{"original":{"3LetterCode":"TPE","name":"TAIPEI"}},"terminalKey":"T1","gate":[],"status":{"status":"GO TO GATE"},"checkInCounterOrArrivalLobby":{"nameOfCheckInOrArrival":[],"changeNameOfCheckInOrArrival":[]},"codeShare":[]},
{"flightCode":"QF0062","airline":{"2LetterCode":"QF","name":"QANTAS"},"date":"2027-01-01","scheduledTime":"06:00","airport":{"original":{"3LetterCode":"BNE","name":"BRISBANE"}},"terminalKey":"T2"}]}}
"""
let narita = Narita.parse(try JSONDecoder().decode(Narita.Answer.self, from: Data(nrt.utf8)).flights.data)
equal(brief(narita, Narita.zone), ["NH815 ICN 31 23:50 01 00:20 delayed T1 22 D/E|JL5203 DL788|", "TR875 TPE 31 18:00 - boardingSoon T1  ||", "QF62 BNE 01 06:00 - scheduled T2  ||"])

// Dubai: local times that claim to be UTC, arrivals and the second airport left out
func dubai(_ rest: String, _ flag: String = "D", _ home: String = "DXB") -> String { #"{"arrivalDepartureFlag":"\#(flag)","homePort":"\#(home)","aircraftTerminal":"3",\#(rest)}"# }
let dxb = [dubai(#""flightNumber":"EK 205","airlineCode_iata":"EK","airlineName":"Emirates","destination_iata":"JFK","destinationName":"New York","via_iata":"MXP","viaName":"Milan","gateNumber":"A21","flightStatus":"Gate Open","jointFlightNumber":"QF 8205\tAZ 7000\tTP 1","scheduledoffblockTime":"2026-12-31T09:45:00Z","estimatedOffBlockTime":"2026-12-31T09:45:00Z""#),
           dubai(#""flightNumber":"FYC728","airlineName":"Fly Cham","destination_iata":"DAM","destinationName":"Damascus","flightStatus":"Estimated","scheduledoffblockTime":"2026-12-31T10:00:00Z","estimatedOffBlockTime":"2026-12-31T10:40:00Z""#),
           dubai(#""flightNumber":"EK 1","flightStatus":"Landed""#, "A"), dubai(#""flightNumber":"U6 802","destination_iata":"SVX","scheduledoffblockTime":"2026-12-31T10:00:00Z""#, "D", "DWC")]
let gulf = Dubai.parse(try JSONDecoder().decode(Dubai.File.self, from: Data(#"{"Flights":[\#(dxb.joined(separator: ","))]}"#.utf8)).Flights)
equal(brief(gulf, Dubai.zone), ["EK205 JFK 31 09:45 - boardingSoon T3 A21 |QF8205 AZ7000|MXP", "FYC728 DAM 31 10:00 31 10:40 delayed T3  ||"]); equal([gulf[0].stopCity, gulf[1].airline], ["Milan", "Fly Cham"])
equal(gulf[0].scheduled, ISO8601DateFormatter().date(from: "2026-12-31T05:45:00Z")!)

// Oslo: Latin-1, UTC, stops on the way, a round trip, and the name of the source
func oslo(_ number: String, _ time: String, _ rest: String) -> String { "<flight><airline>\(number.prefix(2))</airline><flight_id>\(number)</flight_id><schedule_time>2026-12-31T\(time):00Z</schedule_time><arr_dep>D</arr_dep>\(rest)</flight>" }
let osl = "<?xml version=\"1.0\" encoding=\"ISO-8859-1\"?><airport name=\"OSL\"><flights>" + oslo("WF141", "07:15", "<airport>OSL</airport><via_airport>SOG,SDN</via_airport><check_in>1-3</check_in><gate>A26</gate><status code=\"D\" time=\"2026-12-31T07:09:39Z\"/>")
    + oslo("WF163", "23:30", "<airport>AES</airport><via_airport>HOV</via_airport><status code=\"E\" time=\"2026-12-31T23:35:00Z\"/><delayed>Y</delayed>") + oslo("XX1", "08:00", "<airport>BGO</airport><status code=\"C\"/>") + "</flights></airport>"
let north = try Oslo.parse(osl.data(using: .isoLatin1)!, cities: ["AES": "Ålesund"], airlines: ["XX": "Test Air"])
equal(brief(north, Oslo.zone), ["WF141 SDN 31 08:15 31 08:09 departed  A26 1-3|DATA FROM AVINOR|SOG", "WF163 AES 01 00:30 01 00:35 delayed   |DATA FROM AVINOR|HOV", "XX1 BGO 31 09:00 - cancelled   |DATA FROM AVINOR|"])
equal([north[1].city, north[2].airline, north[2].inChinese().city], ["Ålesund", "Test Air", "卑尔根"])
let names = "<?xml version=\"1.0\" encoding=\"ISO-8859-1\"?><airportNames><airportName code=\"AAR\" name=\"Århus\"/></airportNames>"
equal(try Oslo.nodes(names.data(using: .isoLatin1)!, "//airportName").first?.attribute(forName: "name")?.stringValue, "Århus")

// External command and configuration
let custom = try CommandProvider.parse(Data(#"{"airport":"SIN","name":"Singapore","timezone":"Asia/Singapore","flights":[{"scheduled":"2026-12-29T20:15:00+08:00","number":"SQ 12","place":"LAX","gate":"A1","status":"Boarding"}]}"#.utf8), now: Date())
equal(custom.name, "SINGAPORE  SIN"); equal(custom.flights[0].number, "SQ12"); equal(custom.flights[0].status, .boarding)
expect((try? CommandProvider.parse(Data(#"{"airport":"SIN","timezone":"Asia/Singapore","flights":[{"scheduled":"2026-12-29T20:15:00+08:00","number":"SQ 12","place":"LAX","status":"Lost"}]}"#.utf8), now: Date())) == nil, "unknown status must be refused")
equal(Config().provider, "aerodatabox"); equal(Config().airport, "PEK"); equal(Config().fallback, "hkg"); equal(Config().refreshSeconds, 1800)
let partial = try JSONDecoder().decode(Config.self, from: Data(#"{"provider":"tpe","refreshSeconds":1,"airlines":["ci"]}"#.utf8))
equal(partial.screenSeconds, 60); equal(partial.refreshSeconds, 30); equal(partial.airlines, ["CI"]); equal(partial.pageSeconds, 12)
equal(try JSONDecoder().decode(Config.self, from: JSONEncoder().encode(Config())), Config())
// Pace: each public feed has its own, also while it stands in for an airport without quota
let paced = try JSONDecoder().decode(Config.self, from: Data(#"{"refreshSeconds":3600,"refreshByProvider":{"HKG":120,"command":5}}"#.utf8))
equal(["hkg", "tpe", "command", "hnd"].map { paced.refreshByProvider[$0] }, [120, 300, 30, 600]); equal(paced.interval(after: nil), 3600); equal(partial.interval(after: nil), 300)
var standIn = Schedule(iata: "HKG", name: "", zone: HongKong.zone, flights: [], fetched: Date()); equal(paced.interval(after: standIn), 3600)
func stale(_ s: Schedule, _ c: Config) -> Int { let p = s.payload(c, now: Date()); return Int(p[40]) | Int(p[41]) << 8 }
equal(stale(standIn, paced), 10800); standIn.note = "no quota"; equal(paced.interval(after: standIn), 120); equal(stale(standIn, paced), 1800)

// AeroDataBox: a cut-down real answer for PEK
func leg(_ number: String, _ share: String, _ status: String, _ time: String, _ revised: String, _ to: String, _ gate: String?, _ desk: String = "JK", airline: String = #"{"name":"Air China","iata":"CA"}"#) -> String {
    #"{"departure":{"scheduledTime":{"utc":"2026-12-30 \#(time)Z","local":"2026-12-30 11:25+08:00"},"revisedTime":{"utc":"2026-12-30 \#(revised)Z","local":""},"terminal":"3","checkInDesk":"\#(desk)",\#(gate.map { #""gate":"\#($0)","# } ?? "")"quality":["Basic","Live"]},"arrival":{"airport":\#(to),"quality":[]},"number":"\#(number)","status":"\#(status)","codeshareStatus":"\#(share)","isCargo":false,"airline":\#(airline)}"#
}
let sha = #"{"iata":"SHA","name":"Shanghai"}"#, op = "IsOperator", cs = "IsCodeshared"
let pek = "{\"departures\":[" + [
    leg("ZH 1857", cs, "Departed", "03:25", "03:39", #"{"name":"Jiaxing Nanhu"}"#, "C13"), leg("CA 1857", op, "Departed", "03:25", "03:39", #"{"name":"Jiaxing Nanhu"}"#, "C13"),
    leg("MU 5110", op, "GateClosed", "04:00", "04:00", sha, "36", "E01-E22G01-G10", airline: #"{"name":"China Eastern","iata":"MU"}"#), leg("HO 5325", cs, "GateClosed", "04:00", "04:00", sha, "36"), leg("MU 5110", op, "GateClosed", "04:00", "04:00", sha, "36"),
    leg("MU 5118", op, "Expected", "08:00", "08:00", sha, nil), leg("CA 1517", op, "Expected", "08:00", "08:20", sha, nil), leg("ZH 1517", cs, "Expected", "08:00", "08:20", sha, nil),
    leg("HU 7237", op, "Expected", "08:05", "08:10", #"{"iata":"XIY","name":"Xianyang"}"#, "20", "", airline: #"{"name":"Hainan","iata":"HU"}"#),
    leg("ET 605", op, "Canceled", "08:10", "08:40", #"{"iata":"ADD","name":"Addis Ababa"}"#, nil, "101-110", airline: #"{"name":"Ethicpian  Airlines"}"#),
    leg("CA 1", op, "CanceledUncertain", "08:15", "08:15", sha, "1"), leg("CA 2", op, "Boarding", "08:16", "08:16", sha, "2")].joined(separator: ",") + "]}"
let noon = format("yyyy-MM-dd HH:mm", TimeZone(identifier: "UTC")!).date(from: "2026-12-30 04:00")!
let beijing = try AeroDataBox.parse(Data(pek.utf8), airport: "PEK", now: noon), b = beijing.flights
equal(b.map(\.number), ["CA1857", "MU5110", "CA1517", "MU5118", "HU7237", "ET605", "CA1", "CA2"])
equal(b.map(\.status), [.departed, .gateClosed, .delayed, .scheduled, .estimated, .cancelled, .scheduled, .boarding])
equal(b.map(\.footnote).prefix(3), ["ZH1857", "HO5325", "DATA AERODATABOX"])
equal(b[0].place, "JNH"); equal(b[0].city, "Jiaxing"); equal(b[1].desk, "EG"); equal(b[1].terminal, "T3"); equal(b[1].airline, "China Eastern")
equal(b[4].city, "Xi'an"); equal(b[4].airline, "Hainan Airlines"); equal(b[5].desk, "101"); equal(b[5].airline, "Ethiopian Airlines"); equal(b[5].estimated, nil)
equal(beijing.zone.secondsFromGMT(), 28800); equal(AeroDataBox.offset("2026-12-30 11:25-03:30")?.secondsFromGMT(), -12600)
equal(try AeroDataBox.parse(Data("{}".utf8), airport: "PEK", now: noon).flights.count, 0)

// Destinations without a code, flights that the feed does not mark as operated, and shared numbers without a gate
func row(_ number: String, _ share: String, _ time: String, _ to: String, plane: String? = "A320", gate: String? = nil, terminal: String? = nil) -> String {
    #"{"departure":{"scheduledTime":{"utc":"2026-12-30 \#(time)Z","local":"2026-12-30 14:00+06:00"},\#(gate.map { #""gate":"\#($0)","# } ?? "")"quality":[]},"arrival":{"airport":\#(to),\#(terminal.map { #""terminal":"\#($0)","# } ?? "")"quality":[]},"number":"\#(number)","status":"Unknown",\#(plane.map { #""aircraft":{"model":"\#($0)"},"# } ?? "")"codeshareStatus":"\#(share)"}"#
}
func answer(_ airport: String, _ rows: [String]) throws -> Schedule { try AeroDataBox.parse(Data("{\"departures\":[\(rows.joined(separator: ","))]}".utf8), airport: airport, now: noon) }
func seen(_ rows: [String]) throws -> [String] { try answer("SZX", rows).flights.map { "\($0.number) \($0.place) \($0.city) \($0.stop.isEmpty ? "" : "via \($0.stopCity) ")\($0.footnote)" } }
func named(_ n: String) -> String { #"{"name":"\#(n)"}"# }
func coded(_ c: String, _ n: String) -> String { #"{"iata":"\#(c)","name":"\#(n)"}"# }
let maybe = "Unknown", credit = "DATA AERODATABOX"
equal(try seen([row("MU 1", maybe, "04:00", named("Shanghai Pudong"), plane: nil), row("CA 2", maybe, "04:00", coded("PVG", "Shanghai")), row("3U 3", maybe, "04:00", named("Shanghai"), plane: nil)]), ["CA2 PVG Shanghai MU1 3U3"])
equal(try seen([row("CA 1", op, "04:00", coded("CTU", "Chengdu")), row("CA 2", op, "05:00", coded("TFU", "Chengdu")), row("ZH 2", cs, "05:00", named("Chengdu"), plane: nil)]), ["CA1 CTU Chengdu \(credit)", "CA2 TFU Chengdu ZH2"])
equal(try seen([row("GX 1", op, "04:00", named("Ba")), row("HO 2", op, "04:05", named("Long-Poynt")), row("MF 3", op, "04:10", named("Syamyn")), row("9H 4", op, "04:15", coded("TEN", "Xi'an"))]),
      ["GX1 BFJ Bijie \(credit)", "HO2 YLX Yulin Guangxi \(credit)", "MF3 XMN Xiamen \(credit)", "9H4 XIY Xi'an via Tongren \(credit)"])
equal(try seen([row("AA 1", op, "04:00", coded("AEX", "Alexandria")), row("BA 2", cs, "04:00", named("Alexandria"), plane: nil)]), ["AA1 AEX Alexandria BA2"])
equal(try seen([row("3L 1", op, "04:00", named("Alexandria")), row("9H 2", op, "04:05", coded("TEN", "Xi'an")), row("MU 3", cs, "04:05", named("Xi'an"), plane: nil)]), ["3L1 HBE Alexandria \(credit)", "9H2 XIY Xi'an via Tongren MU3"])
equal(try seen([row("CZ 1", op, "04:00", named("Unknown")), row("GJ 2", cs, "04:00", named("Unknown")), row("CZ 3", op, "04:05", named("Nowhere"))]), ["CZ1 --- --- \(credit)", "CZ3 --- Nowhere \(credit)"])
equal(try seen([row("CZ 1", op, "04:00", sha, terminal: "2"), row("MU 2", op, "04:00", sha, terminal: "2"), row("HO 3", cs, "04:00", sha)]), ["CZ1 SHA Shanghai \(credit)", "MU2 SHA Shanghai \(credit)"])      // whose number HO3 is, nobody says
equal(try seen([row("LO 1", op, "04:00", sha), row("TK 2", op, "04:00", sha, terminal: "D"), row("JU 3", op, "04:00", sha)]), ["TK2 SHA Shanghai LO1 JU3"])
equal(try seen([row("NH 1", op, "04:00", sha, gate: "5"), row("HD 2", op, "04:00", sha, gate: "5"), row("JL 3", op, "04:00", sha, gate: "6")]), ["NH1 SHA Shanghai HD2", "JL3 SHA Shanghai \(credit)"])
equal(try seen([row("AV 4510", op, "04:00", sha, gate: "6"), row("BR 27", op, "04:00", sha, gate: "6"), row("CM 8014", op, "04:00", sha, gate: "6")]), ["BR27 SHA Shanghai AV4510 CM8014"])     // the airline's own number
let west = try answer("URC", [row("APZ 12", op, "08:00", sha), row("VJA 34", op, "08:05", sha)])
equal(west.zone.secondsFromGMT(), 28800); equal(west.flights[0].number, "YP12"); equal(west.flights[1].inChinese().airline.contains("越捷"), false)     // Xinjiang runs on Beijing time
equal(try answer("ALA", [row("KC 1", op, "08:00", sha)]).zone.secondsFromGMT(), 21600)
for (code, all) in AeroDataBox.names { expect(Chinese.airports[code] != nil && !all.isEmpty, code) }

// Keys: even use, quota, refusal, fallback, recovery. Nothing here goes to the network.
let box = FileManager.default.temporaryDirectory.appendingPathComponent("fids-check-\(UUID().uuidString)"), keyBox = box.appendingPathComponent("keys"), stateFile = box.appendingPathComponent("state/quota.json")
try FileManager.default.createDirectory(at: keyBox, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: box) }
func addKey(_ name: String, _ text: String, mode: Int = 0o600) throws {
    let u = keyBox.appendingPathComponent(name)
    try Data(text.utf8).write(to: u)
    try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: u.path)
}
nonisolated(unsafe) var units = ["alpha": 8, "beta": 8], calls = [String](), answer: [String: Int] = [:]
struct Spare: Provider { func fetch(now: Date) async throws -> Schedule { Schedule(iata: "HKG", name: "", zone: HongKong.zone, flights: [], fetched: now) } }
func box(_ fallback: Provider? = Spare()) -> AeroDataBox {
    AeroDataBox(airport: "PEK", fallback: fallback, ring: { KeyRing(directory: keyBox, stateURL: stateFile) }, send: { r in
        let key = r.value(forHTTPHeaderField: "x-rapidapi-key")!
        calls.append(key)
        expect(!r.url!.absoluteString.contains(key), "key in the address")
        var code = answer[key] ?? 200
        if code == 200 { if units[key]! < 2 { code = 429 } else { units[key]! -= 2 } }
        let h = code == 403 ? [:] : ["X-RateLimit-api-units-remaining": "\(units[key] ?? 0)", "x-ratelimit-api-units-limit": "400", "x-ratelimit-api-units-reset": "86400",
                                     "x-ratelimit-requests-remaining": "1500", "x-ratelimit-requests-reset": "999999"]
        return (Data(code == 200 ? pek.utf8 : "{}".utf8), HTTPURLResponse(url: r.url!, statusCode: code, httpVersion: nil, headerFields: h)!)
    })
}
equal(try await box().fetch(now: noon).note, "no quota for PEK: no key in ~/.rapidapi. Showing HKG instead"); equal(calls, [])
try addKey("key1", "alpha\n"); try addKey("key2", "  beta \n\n"); try addKey("key3", "gamma", mode: 0o644); try addKey("key4", "\n"); try addKey(".DS_Store", "junk")
for _ in 0..<8 { equal(try await box().fetch(now: noon).iata, "PEK") }
equal(calls.filter { $0 == "alpha" }.count, 4); equal(calls.filter { $0 == "beta" }.count, 4); equal(Set(calls.prefix(2)).count, 2)
var spare = try await box().fetch(now: noon)                                        // both empty: no more requests
equal(spare.iata, "HKG"); equal(calls.count, 8); expect(spare.note.contains("key1 used up until") && spare.note.contains("key3 is open to other users") && spare.note.contains("key4 is empty"), spare.note)
expect((try? await box(nil).fetch(now: noon)) == nil, "without a fallback this is an error")
units = ["alpha": 400, "beta": 400]
equal(try await box().fetch(now: noon.addingTimeInterval(86000)).iata, "HKG"); equal(try await box().fetch(now: noon.addingTimeInterval(86500)).iata, "PEK")
calls = []; answer = ["alpha": 403, "beta": 429]                                   // refused key, then "too fast" with quota left: keep the old board
do { _ = try await box().fetch(now: noon.addingTimeInterval(86500)); expect(false, "429") } catch { expect("\(error)".contains("slow down"), "\(error)") }
equal(Set(calls), ["alpha", "beta"]); answer = ["alpha": 403]; calls = []
equal(try await box().fetch(now: noon.addingTimeInterval(86500)).iata, "PEK"); equal(calls, ["beta"])     // a refused key goes last
answer = ["alpha": 500, "beta": 500]
do { _ = try await box().fetch(now: noon.addingTimeInterval(86500)); expect(false, "500") } catch { equal("\(error)", "HTTP 500 from AeroDataBox") }
try FileManager.default.removeItem(at: keyBox.appendingPathComponent("key1")); try addKey("key2", "delta"); answer = ["delta": 200]; units["delta"] = 2
try FileManager.default.setAttributes([.modificationDate: noon.addingTimeInterval(5000)], ofItemAtPath: keyBox.appendingPathComponent("key2").path)
spare = try await box().fetch(now: noon.addingTimeInterval(86500)); equal(spare.source.hasPrefix("AeroDataBox, key2 used up until"), true)
let kept = try String(contentsOf: stateFile, encoding: .utf8)
for word in ["alpha", "beta", "gamma", "delta", "key1"] { expect(!kept.contains(word), "\(word) in the quota file") }

// Swift sender against the firmware's C receiver
let stamp = format("yyyy-MM-dd HH:mm", HongKong.zone), now = stamp.date(from: "2026-12-29 20:01")!
let schedule = Schedule(iata: "HKG", name: "HONG KONG  HKG", zone: HongKong.zone, flights: flights, fetched: now)
var c = Config()
reset()
equal(Wire.crc32(Data("123456789".utf8)), 0xcbf4_3926)
let payload = schedule.payload(c, now: now)
for packet in [20, 23, 100, 182, 244] { equal(deliver(payload, packet: packet), 0) }
equal(sim_boards(), 5); equal(sim_flights(), 6)
let day = UInt32(calendar(TimeZone(identifier: "UTC")!).dateComponents([.day], from: Date(timeIntervalSince1970: 946_684_800), to: Date(timeIntervalSince1970: 1_798_502_400)).day!) * 86400
equal(row(0), ["UO1", "NRT", "NRT", "HKE", "201", "T2", "R", "CX2 QR3", "1", "\(day + 72000)", "\(day + 72300)", ""])
equal(row(5)[0], "SQ899"); equal(row(5)[10], "\(day + 86400 + 1200)")
equal(deliver(payload, damage: true), 3); equal(sim_boards(), 5)                  // damage leaves the old board
c.airlines = ["EK"]; equal(schedule.current(c, now: now).map(\.number), ["EK383"]); c.airlines = []
c.airports = ["SIN", "SYD"]; equal(schedule.current(c, now: now).count, 2); c.airports = []; c.maxFlights = 2; equal(schedule.current(c, now: now).count, 2)
c.maxFlights = 30
equal(schedule.current(c, now: now, room: 3).count, 3)                            // an older badge gets what it can hold
c.hoursAhead = 1; equal(schedule.current(c, now: now).map(\.number), schedule.current(Config(), now: now).filter { $0.due <= now.addingTimeInterval(3600) }.map(\.number))
var night = Schedule(iata: "HKG", name: "", zone: HongKong.zone, flights: (0..<40).map { var f = Flight(scheduled: now.addingTimeInterval(Double($0) * 60 + 7 * 3600)); f.number = "CX\($0)"; return f }, fetched: now)
c = Config(); equal(night.current(c, now: now).count, 6)                          // nothing for hours: the next page
var last = Flight(scheduled: now.addingTimeInterval(600)); last.number = "CX999"; night.flights.append(last)
equal(night.current(c, now: now).map(\.number), ["CX999"])                        // the last one tonight stands alone
reset(); equal(deliver(night.payload(c, now: now)), 0); equal(sim_flights(), 1)
equal(night.current(c, now: now.addingTimeInterval(5 * 3600)).count, 30); reset(); equal(deliver(night.payload(c, now: now.addingTimeInterval(5 * 3600))), 0); equal(sim_flights(), 30)
equal([UInt8](payload[42..<44]), [60, 0])
c.screenSeconds = 0; equal([UInt8](schedule.payload(c, now: now)[42..<44]), [255, 255]); c.screenSeconds = 60                // stays on
equal(try JSONDecoder().decode(Config.self, from: Data(#"{"screenSeconds":3}"#.utf8)).screenSeconds, 10)
equal(partial.brightness, 100); equal(partial.volume, 30)
for (light, loud, sent) in [(100, 30, 100 << 8 | 30), (5, 0, 5 << 8), (0, -1, 5 << 8), (45, 65, 45 << 8 | 65), (999, 999, 100 << 8 | 100)] {
    let tuned = try JSONDecoder().decode(Config.self, from: Data(#"{"brightness":\#(light),"volume":\#(loud)}"#.utf8))
    let r = feed(Wire.settings(tuned)); equal(r[0].command, Wire.Command.settings); equal([UInt8](r[0].body), [0]); equal(Int(sim_settings()), sent)
    equal(schedule.payload(tuned, now: now)[3], 0)
}
equal(payload[3], 0); c.screenKey = 2; c.touch.flipX = true; equal(schedule.payload(c, now: now)[3], 0x22); c.screenKey = 0; c.touch.flipX = false
let demo = try await Demo().fetch(now: now)
reset(); equal(deliver(demo.payload(c, now: now)), 0); equal(sim_flights(), 10)
reset(); equal(deliver(Schedule(iata: "HKG", name: "", zone: HongKong.zone, flights: [], fetched: now).payload(c, now: now)), 0); equal(sim_flights(), 0)
// Chinese: the tables, what the badge can draw, and a board all the way through
for (code, name) in Chinese.airports { expect(code.count == 3 && (1...Wire.longest).contains(name.count) && name.allSatisfy(badgeFont.contains), "\(code) \(name)") }
for (code, name) in Chinese.short { expect((1...5).contains(name.count) && Chinese.airports[code]!.count > 5 && name.allSatisfy(Set(fontSteps.prefix(2).map(\.characters).joined()).contains), "\(code) \(name)") }
equal(["EZE", "EZE", "EZE", "PEK", "YGW", "???"].enumerated().map { Chinese.city($1, longest: [7, 6, 5, 5, 6, 7][$0]) }, ["布宜诺斯艾利斯", "布宜诺斯", "布宜诺斯", "北京首都", nil, nil])
for (code, name) in Chinese.airlines { expect(code.count == 2 && (2...8).contains(name.count) && name.allSatisfy(badgeFont.contains), "\(code) \(name)") }
expect(Chinese.airports.count > 600 && Chinese.airlines.count > 150, "names")
equal(Int(sim_characters()), badgeFont.count); for c in badgeFont { expect(sim_has(c.unicodeScalars.first!.value) == 1, "\(c) is not in the firmware, run make_han.py") }
for code in ["TWU", "VDH", "ONT"] { expect(Chinese.airports[code] != nil, code) }
for code in ["9G", "RF", "NU", "HB", "BI", "7G"] { expect(Chinese.airlines[code] != nil && airlineNames[code] != nil, code) }
for code in ["JNH", "NZH", "YTY"] { expect(Chinese.airports[code] != nil && AeroDataBox.codes.values.contains(code), code) }
// An older font: a name that it cannot draw in full stays in English
let firstFont = Set(fontSteps[0].characters), secondFont = firstFont.union(fontSteps[1].characters)
expect(fontSteps.prefix(2).map(\.firmware) == ["1.2.0", "1.2.2"] && firstFont.count == 907 && secondFont.count == 1068 && badgeFont.count == fontSteps.map(\.characters.count).reduce(0, +), "fonts")
for (hello, font) in [([2, 24], []), ([2, 30, 1], []), ([2, 30, 3], firstFont), ([2, 30, 3, 0x8b, 3], firstFont), ([2, 30, 7, 0x2b, 4], firstFont), ([2, 30, 7, 0x2c, 4], secondFont), ([2, 30, 3, 255, 255], badgeFont)] as [([UInt8], Set<Character>)] { equal(Wire.font(hello: Data(hello)), font) }
var kushiro = Flight(scheduled: Date()); kushiro.number = "CI7520"; kushiro.place = "KUH"; kushiro.city = "Kushiro"
let long = { var f = Flight(scheduled: Date()); f.number = "AC1"; f.place = "YPX"; f.city = "Puvirnituq"; return f }()
equal([long.inChinese().city, long.inChinese(secondFont, longest: Wire.longest(hello: Data([2, 30, 7]))).city], ["普维尔尼图克", "Puvirnituq"])       // too long for the list of an older badge
equal(kushiro.inChinese().city, "钏路"); equal(kushiro.inChinese(firstFont).city, "Kushiro"); equal(kushiro.inChinese(firstFont).airline, "中华航空")
func chinese(_ s: String, _ n: Int) -> String { var d = Data(); d.field(s, n, font: badgeFont); equal(d.count, n); return String(decoding: d.prefix { $0 != 0 }, as: UTF8.self) }
equal(chinese("北京首都 PEK", 24), "北京首都 PEK"); equal(chinese("中国国际航空", 8), "中国"); equal(chinese("Zürich", 24), "Zurich"); equal(chinese("鑫淼", 24), "xin miao")
equal(try JSONDecoder().decode(Config.self, from: Data(#"{"language":"zh-CN"}"#.utf8)).language, "zh"); equal(try JSONDecoder().decode(Config.self, from: Data(#"{"language":"fr"}"#.utf8)).language, "en")
c.language = "zh"
var mixed = beijing; mixed.flights[0].status = .scheduled; mixed.flights[1].status = .boarding; mixed.flights[1].place = "XXX"; mixed.flights[1].city = "Nowhere"; mixed.flights[3].stop = "BNE"; mixed.flights[3].stopCity = "Brisbane"; mixed.flights[2].stop = "BKK"; mixed.flights[2].stopCity = "Bangkok"
reset(); equal(deliver(mixed.payload(c, now: noon.addingTimeInterval(-1800))), 0); equal(sim_flights(), 8)
let shown = (0..<8).map { row($0) }
equal(Array(shown[0].prefix(4)), ["CA1857", "JNH", "嘉兴", "中国国际航空"]); equal(Array(shown[1].prefix(4)), ["MU5110", "XXX", "Nowhere", "中国东方航空"])
expect(shown.contains { $0[0] == "MU5118" && $0[2] == "上海虹桥" && $0[7] == "DATA AERODATABOX" && $0.last == "布里斯班" }, "via"); expect(shown.contains { $0[2] == "亚的斯亚贝巴" && $0[3] == "埃塞俄比亚航空" }, "ADD")
equal(deliver(mixed.payload(c, now: noon.addingTimeInterval(-1800), stops: false)), 0)           // a badge without that line has it in the small print
func small(_ number: String) -> [String] { (0..<8).map(row).filter { $0[0] == number }.flatMap { [$0[7], $0[11]] } }
equal(small("CA1517"), ["经停 曼谷", ""]); equal(small("MU5118"), ["经停 BNE", ""])
equal(deliver(mixed.payload(c, now: noon.addingTimeInterval(-1800), font: [], stops: false)), 0); equal(small("CA1517") + small("MU5118"), ["VIA BKK", "", "VIA BNE", ""])
equal(Wire.stops(hello: Data([2, 30, 7, 1, 1])), true); equal(Wire.stops(hello: Data([2, 30, 3])), false)
equal(mixed.payload(c, now: noon)[3], 0x40); equal(mixed.payload(c, now: noon, font: [])[3], 0)            // firmware without the characters gets English
equal(deliver(mixed.payload(c, now: noon, font: [])), 0); equal(row(1)[2].allSatisfy(\.isASCII), true)
var frames = [[UInt16]]()
for language in ["en", "zh"] { c.language = language; equal(deliver(mixed.payload(c, now: noon)), 0); for r in [-1, 0] { var px = [UInt16](repeating: 0, count: 360 * 360); sim_render(Int32(r), &px); frames.append(px) } }
expect(frames[0] != frames[2] && frames[1] != frames[3], "the two languages look the same"); c.language = "en"
let settingsFile = box.appendingPathComponent("config.json")
try Data(#"{"airport":"SHA","mine":[1,2],"volume":20}"#.utf8).write(to: settingsFile); try Config.set("language", to: "zh", in: settingsFile)
let changed = try Config.load(settingsFile); equal(changed.language, "zh"); equal(changed.airport, "SHA"); equal(changed.volume, 20); equal(try String(contentsOf: settingsFile, encoding: .utf8), "{\n  \"language\": \"zh\",\"airport\":\"SHA\",\"mine\":[1,2],\"volume\":20}")
try Config.set("language", to: "en", in: settingsFile); equal(try Config.load(settingsFile).language, "en"); equal(try Config.load(settingsFile).airport, "SHA")
try Data("{}".utf8).write(to: settingsFile); try Config.set("language", to: "zh", in: settingsFile); equal(try Config.load(settingsFile).language, "zh")
// Battery readings
equal(Power(diagnostics: Data(count: 24)), nil)
var reading = Data(count: 40)
for (i, v) in [24: 0x6e, 25: 0x0f, 26: 64, 27: 1 | 2 | 16, 30: 0x40, 32: 0xb0, 33: 4, 34: 0x33, 35: 34, 37: 1, 38: 1] { reading[i] = UInt8(v) }
let power = Power(diagnostics: reading)!
reading.append(contentsOf: [0, 0, 0, 1, 0, 80, 30, 1]); equal(Power(diagnostics: reading)!.firmware, "1.1.0"); reading = reading.prefix(40)
equal(power.summary, "battery 64% 3.95 V, charging 200 mA"); equal(power.firmware, "1.1"); equal(power.restart, "long press"); expect(power.rescueArmed, "rescue key")
reading[28] = 1; reading[29] = 1; reading[30] = 0; reading[31] = 0x10; equal(Power(diagnostics: reading)!.restart, "wake")     // as read from a badge that had been switched off
reading[27] = 32 | 2 | 1; reading[26] = 59; reading[35] = 0
let later = Power(diagnostics: reading)!
equal(later.milliamps, 20); expect(!later.rescueArmed, "rescue key"); expect(later.differs(from: power), "change")

var gate = Gate()
equal(gate.open, false); gate.seen(lit: true); equal(gate.open, true)          // the first download, once a lit badge answers
gate.started(); equal(gate.open, false); equal(gate.held, false); gate.expired(); equal(gate.open, true)
gate.seen(lit: false); equal(gate.open, false); equal(gate.held, true)         // dark: wait
gate.woken(); equal(gate.open, true); gate.started(); gate.seen(lit: false); equal(gate.held, false)
gate.expired(); gate.connected(); equal(gate.open, false); equal(gate.held, false)              // a new connection has to answer first
print("PASS: download pacing, battery readings, Chinese names and characters, text fields, HKG, TPE, HND, NRT, DXB, OSL and AeroDataBox parsing, key rotation and quota fallback, command provider, config, Swift to firmware interop at 5 packet sizes, damaged upload")
