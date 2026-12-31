import Foundation

public struct Config: Codable, Equatable {
    /// "aerodatabox", "hkg", "tpe", "hnd", "nrt", "dxb", "osl", "command" or "demo".
    public var provider = "aerodatabox"
    /// For provider "aerodatabox": the airport, and the provider that takes over while no key has quota. Empty means none.
    public var airport = "PEK", fallback = "hkg"
    /// Seconds between downloads. Values below 30 are raised to 30.
    public var refreshSeconds = 1800
    /// The same for single providers, by name. The public feeds are free and change every few minutes. Haneda and Dubai send large files.
    public var refreshByProvider = ["hkg": 300, "tpe": 300, "nrt": 300, "osl": 300, "hnd": 600, "dxb": 600]
    /// Seconds each page of six flights stays on the badge.
    public var pageSeconds = 12
    /// Five pages. A badge that holds fewer gets as many as it says.
    public var maxFlights = 30
    /// Flights later than this many hours stay off the board, so a quiet evening is one short page.
    public var hoursAhead = 6
    /// Only show these airlines, e.g. ["CX", "SQ"]. Empty shows all.
    public var airlines: [String] = []
    /// Only show flights to these airports, e.g. ["SIN", "SFO"]. Empty shows all.
    public var airports: [String] = []
    /// Bluetooth name such as "FIDS-1A2B". Empty stays with the badge found first.
    public var badge = ""
    /// For provider "command": program and arguments that print the documented JSON.
    public var command: [String] = []
    public var touch = Touch()
    /// The screen goes dark after this long without input. 0 keeps it on.
    public var screenSeconds = 60
    /// Backlight and speaker in percent. The badge takes a value when it changes here, otherwise
    /// what was chosen on the badge stays. Volume 0 is silent.
    public var brightness = 100, volume = 30
    /// Words and names on the badge: "en", or "zh" for Simplified Chinese.
    public var language = "en"
    public var chinese: Bool { language == "zh" }
    /// Which button switches the screen. 0 is the upper one, 1 to 3 pick the "lastKey" that "fids diag" shows.
    public var screenKey = 0

    public struct Touch: Codable, Equatable {
        public var swapXY = false, flipX = false, flipY = false
        public init() {}
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            swapXY = try c.decodeIfPresent(Bool.self, forKey: .swapXY) ?? false
            flipX = try c.decodeIfPresent(Bool.self, forKey: .flipX) ?? false
            flipY = try c.decodeIfPresent(Bool.self, forKey: .flipY) ?? false
        }
    }

    /// Seconds from the download that brought `last` to the next one. A stand-in for the airport keeps its own pace.
    public func interval(after last: Schedule?) -> Int {
        refreshByProvider[(last?.note.isEmpty == false ? fallback : provider).lowercased()] ?? refreshSeconds
    }

    /// Every download costs quota.
    public var metered: Bool { provider.lowercased() == "aerodatabox" }

    public init() {}
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), d = Config()
        provider = try c.decodeIfPresent(String.self, forKey: .provider) ?? d.provider
        airport = (try c.decodeIfPresent(String.self, forKey: .airport) ?? d.airport).uppercased()
        fallback = try c.decodeIfPresent(String.self, forKey: .fallback) ?? d.fallback
        refreshSeconds = max(30, try c.decodeIfPresent(Int.self, forKey: .refreshSeconds) ?? d.refreshSeconds)
        for (name, seconds) in try c.decodeIfPresent([String: Int].self, forKey: .refreshByProvider) ?? [:] { refreshByProvider[name.lowercased()] = max(30, seconds) }
        pageSeconds = min(600, max(4, try c.decodeIfPresent(Int.self, forKey: .pageSeconds) ?? d.pageSeconds))
        maxFlights = min(30, max(1, try c.decodeIfPresent(Int.self, forKey: .maxFlights) ?? d.maxFlights))
        hoursAhead = min(24, max(1, try c.decodeIfPresent(Int.self, forKey: .hoursAhead) ?? d.hoursAhead))
        airlines = (try c.decodeIfPresent([String].self, forKey: .airlines) ?? []).map { $0.uppercased() }
        airports = (try c.decodeIfPresent([String].self, forKey: .airports) ?? []).map { $0.uppercased() }
        badge = try c.decodeIfPresent(String.self, forKey: .badge) ?? ""
        command = try c.decodeIfPresent([String].self, forKey: .command) ?? []
        touch = try c.decodeIfPresent(Touch.self, forKey: .touch) ?? Touch()
        let lit = try c.decodeIfPresent(Int.self, forKey: .screenSeconds) ?? d.screenSeconds
        screenSeconds = lit <= 0 ? 0 : min(3600, max(10, lit))
        brightness = min(100, max(5, try c.decodeIfPresent(Int.self, forKey: .brightness) ?? d.brightness))
        volume = min(100, max(0, try c.decodeIfPresent(Int.self, forKey: .volume) ?? d.volume))
        language = (try c.decodeIfPresent(String.self, forKey: .language) ?? d.language).lowercased().hasPrefix("zh") ? "zh" : "en"
        screenKey = min(3, max(0, try c.decodeIfPresent(Int.self, forKey: .screenKey) ?? 0))
    }

    public static let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/e05-fids")
    public static let defaultURL = directory.appendingPathComponent("config.json")
    /// The badge this Mac delivered to first. Others nearby are left alone.
    public static let badgeURL = directory.appendingPathComponent("badge.id")

    /// Changes one setting and leaves the rest of the file as it is.
    public static func set(_ key: String, to value: String, in url: URL) throws {
        _ = try load(url)
        var text = try String(contentsOf: url, encoding: .utf8)
        let entry = "\"\(key)\": \"\(value)\""
        if let old = text.range(of: "\"\(key)\"\\s*:\\s*\"[^\"]*\"", options: .regularExpression) {
            text.replaceSubrange(old, with: entry)
        } else if let brace = text.firstIndex(of: "{") {
            let rest = text[text.index(after: brace)...]
            let empty = rest.first { !$0.isWhitespace } == "}"
            text.insert(contentsOf: "\n  " + entry + (empty ? "\n" : ","), at: rest.startIndex)
        }
        guard let all = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], all[key] as? String == value else {
            throw FIDSError("cannot change \(key) in \(url.path), please edit it by hand")
        }
        try Data(text.utf8).write(to: url, options: .atomic)
    }

    public static func load(_ url: URL) throws -> Config {
        if !FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let e = JSONEncoder()
            e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try e.encode(Config()).write(to: url)
        }
        return try JSONDecoder().decode(Config.self, from: Data(contentsOf: url))
    }
}

public struct FIDSError: Error, CustomStringConvertible {
    public let description: String
    public init(_ text: String) { description = text }
}
