import Foundation

/// Battery and safety readings in the diagnostics reply.
public struct Power: Codable, Equatable {
    public var firmware = "", millivolts = 0, percent = 0, milliamps = 0
    public var usb = false, charging = false, full = false, waiting = false
    public var rescueArmed = false, restart = ""

    /// Bytes 24..<40 of the reply, nil when it is shorter.
    public init?(diagnostics d: Data) {
        let b = [UInt8](d)
        guard b.count >= 40 else { return nil }
        firmware = "\(b[37]).\(b[38])" + (b.count > 44 ? ".\(b[44])" : "")
        millivolts = Int(b[24]) | Int(b[25]) << 8
        percent = Int(b[26])
        let flags = b[27], sense = Int(b[32]) | Int(b[33]) << 8
        usb = flags & 1 != 0; charging = flags & 2 != 0; full = flags & 4 != 0; waiting = flags & 8 != 0
        // The charger reports its current as a voltage: 1.2 V is the full 200 mA, or 20 mA while trickling.
        if charging { milliamps = sense * (flags & 32 != 0 ? 20 : 200) / 1200 }
        rescueArmed = b[34] == 0x33 && b[35] == 34
        let reasons: [(Int, String)] = [(19, "watchdog"), (22, "long press"), (26, "USB change"), (25, "software"),
                                        (18, "low voltage"), (17, "power on"), (6, "wake"), (5, "wake"),
                                        (8, "wake")]     // out of the switched off state only this low power part starts anew
        let bits = (0..<4).reduce(UInt32(0)) { $0 | UInt32(b[28 + $1]) << (8 * $1) }
        restart = reasons.first { bits & 1 << $0.0 != 0 }?.1 ?? String(format: "0x%08x", bits)
    }

    public var summary: String {
        let source = full ? "full" : charging ? "charging \(milliamps) mA" : usb ? "on USB, not charging" : "on battery"
        return "battery \(percent)% \(String(format: "%.2f", Double(millivolts) / 1000)) V, \(source)"
    }
    /// Changes worth a line in the log.
    public func differs(from old: Power) -> Bool {
        usb != old.usb || charging != old.charging || full != old.full || waiting != old.waiting
            || rescueArmed != old.rescueArmed || percent / 10 != old.percent / 10
    }
}
