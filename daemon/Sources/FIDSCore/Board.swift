import Foundation

/// Raw values match the ST_ constants in firmware/src/board.h.
public enum Status: UInt8, CaseIterable {
    case scheduled, estimated, boardingSoon, boarding, finalCall, gateClosed, departed, delayed, cancelled
}

public struct Flight: Equatable {
    public var scheduled: Date
    public var estimated: Date?
    public var status = Status.scheduled
    public var number = "", place = "", city = "", airline = "", gate = "", terminal = "", desk = "", footnote = ""
    public var due: Date { estimated ?? scheduled }
    public init(scheduled: Date) { self.scheduled = scheduled }
}

public struct Schedule {
    public var iata: String, name: String, zone: TimeZone, flights: [Flight], fetched: Date
    public var demo = false
    /// Who delivered it, and why it is not the airport asked for.
    public var source = "", note = ""
    public init(iata: String, name: String, zone: TimeZone, flights: [Flight], fetched: Date) {
        self.iata = iata; self.name = name; self.zone = zone; self.flights = flights; self.fetched = fetched
    }

    /// What belongs on a board now: nothing departed or long past, next flight first.
    public func current(_ config: Config, now: Date, room: Int = .max) -> [Flight] {
        let all = flights.filter { f in
            f.status != .departed && f.due > now.addingTimeInterval(-300)
                && (config.airlines.isEmpty || config.airlines.contains(String(f.number.prefix(2))))
                && (config.airports.isEmpty || config.airports.contains(f.place))
        }
        .sorted { ($0.due, $0.number) < ($1.due, $1.number) }
        let soon = all.prefix { $0.due <= now.addingTimeInterval(Double(config.hoursAhead) * 3600) }
        // Nothing for hours: one page of what comes next beats an empty board.
        return Array((soon.isEmpty ? all.prefix(6) : soon).prefix(min(config.maxFlights, room)))
    }

    /// Board format version 1, see docs/protocol.md.
    /// `room` is the number of flights the badge can hold, `chinese` whether its firmware has the characters.
    public func payload(_ config: Config, now: Date, room: Int = .max, chinese: Bool = true) -> Data {
        let translate = chinese && config.chinese
        let list = current(config, now: now, room: room).map { translate ? $0.inChinese : $0 }
        var d = Data("F1".utf8)
        var flags: UInt8 = demo ? 8 : 0
        if config.touch.swapXY { flags |= 1 }
        if config.touch.flipX { flags |= 2 }
        if config.touch.flipY { flags |= 4 }
        flags |= UInt8(config.screenKey) << 4
        if translate { flags |= 0x40 }
        d.append(contentsOf: [1, flags])
        d.le(local(now))
        d.le(UInt16(config.pageSeconds))
        d.append(contentsOf: [UInt8(list.count), 128])
        d.field(iata, 4)
        d.field(translate ? Chinese.airports[iata].map { "\($0) \(iata)" } ?? name : name, 24, chinese: translate)
        d.le(UInt16(min(65535, max(600, config.refreshSeconds * 3))))
        d.le(config.screenSeconds == 0 ? UInt16.max : UInt16(config.screenSeconds))
        d.le(local(fetched))
        for f in list {
            d.le(local(f.scheduled))
            d.le(f.estimated.map(local) ?? 0)
            d.append(contentsOf: [f.status.rawValue, 0])
            d.field(f.number, 8); d.field(f.place, 4); d.field(f.gate, 5); d.field(f.terminal, 4)
            d.field(f.desk, 8); d.field(f.city, 24, chinese: translate); d.field(f.airline, 24, chinese: translate); d.field("", 24); d.field(f.footnote, 16, chinese: translate)
            d.append(0)
        }
        return d
    }

    /// Airport wall-clock seconds since 2000-01-01, so the badge needs no time zone rules.
    func local(_ t: Date) -> UInt32 {
        UInt32(max(0, t.timeIntervalSince1970.rounded(.down) + Double(zone.secondsFromGMT(for: t)) - 946_684_800))
    }
}

extension Data {
    mutating func le<T: FixedWidthInteger>(_ v: T) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
    /// Printable ASCII only, cut at a word when it is too long, NUL padded. With `chinese`
    /// a text stays as it is when the badge has all its characters, three bytes each.
    mutating func field(_ text: String, _ size: Int, chinese: Bool = false) {
        if chinese, text.contains(where: badgeFont.contains), text.allSatisfy({ badgeFont.contains($0) || (" "..."~").contains($0) }) {
            var bytes = [UInt8]()
            for c in text {
                guard bytes.count + c.utf8.count <= size else { break }
                bytes += Array(c.utf8)
            }
            append(contentsOf: bytes + [UInt8](repeating: 0, count: size - bytes.count))
            return
        }
        let latin = text.applyingTransform(.toLatin, reverse: false)?.applyingTransform(.stripDiacritics, reverse: false) ?? text
        var s = latin.unicodeScalars.filter { (32...126).contains($0.value) }.map { Character($0) }
        if s.count > size {
            let cut = s[...size].lastIndex(of: " ") ?? 0
            s = Array(s.prefix(cut > size / 2 ? cut : size))
        }
        append(contentsOf: String(s).utf8)
        append(contentsOf: [UInt8](repeating: 0, count: size - s.count))
    }
}

/// Open upload protocol, see docs/protocol.md and firmware/src/proto.c.
public enum Wire {
    public enum Command { public static let hello: UInt8 = 0x10, begin: UInt8 = 0x20, data: UInt8 = 0x21, commit: UInt8 = 0x22, diag: UInt8 = 0x30, refresh: UInt8 = 0x40, settings: UInt8 = 0x50 }

    public static func frame(_ command: UInt8, _ body: Data = Data(), serial: UInt8 = 0) -> Data {
        var d = Data([0x9e, 0, serial, command, UInt8(body.count & 255), UInt8(body.count >> 8)]) + body
        d[1] = d[2...].reduce(0, &+)
        return d
    }

    /// Brightness and volume, for a badge whose HELLO reply has bit 0 of the third byte set.
    public static func settings(_ config: Config) -> Data {
        frame(Command.settings, Data([UInt8(config.brightness), UInt8(config.volume)]))
    }

    /// The common zlib CRC-32.
    public static func crc32(_ data: Data) -> UInt32 {
        ~data.reduce(0xffff_ffff) { crc, byte in
            (0..<8).reduce(crc ^ UInt32(byte)) { c, _ in c >> 1 ^ (c & 1 == 1 ? 0xedb8_8320 : 0) }
        }
    }

    /// Frames for one board: begin, data chunks, commit with checksum.
    public static func upload(_ payload: Data, chunk: Int) -> [Data] {
        var out = [Data](), size = Data(), crc = Data()
        size.le(UInt16(payload.count))
        out.append(frame(Command.begin, size))
        let step = min(480, max(8, chunk))
        for at in stride(from: 0, to: payload.count, by: step) {
            var body = Data()
            body.le(UInt16(at))
            body.append(payload[at..<min(at + step, payload.count)])
            out.append(frame(Command.data, body))
        }
        crc.le(crc32(payload))
        out.append(frame(Command.commit, crc))
        return out
    }

    public struct Parser {
        var buffer = Data()
        public init() {}
        public mutating func feed(_ data: Data) -> [(command: UInt8, body: Data)] {
            buffer.append(data)
            var out: [(UInt8, Data)] = []
            while let start = buffer.firstIndex(of: 0x9e) {
                buffer = Data(buffer[start...])
                guard buffer.count >= 6 else { return out }
                let size = 6 + Int(buffer[4]) + Int(buffer[5]) << 8
                if size > 512 { buffer.removeFirst(); continue }
                guard buffer.count >= size else { return out }
                if buffer[2..<size].reduce(0, &+) == buffer[1] {
                    out.append((buffer[3], Data(buffer[6..<size])))
                    buffer = Data(buffer[size...])
                } else { buffer.removeFirst() }
            }
            buffer.removeAll()
            return out
        }
    }
}
