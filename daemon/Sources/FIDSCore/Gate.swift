import Foundation

/// Decides when a download may go out: one is due every interval, and it waits until
/// the badge is connected and its screen is lit.
public struct Gate {
    public private(set) var due = true
    /// nil until the badge has answered on this connection.
    public private(set) var dark: Bool?
    public init() {}

    public mutating func expired() { due = true }
    public mutating func started() { due = false }
    public mutating func connected() { dark = nil }
    /// The user lit the screen or asked for fresh data.
    public mutating func woken() { dark = false }
    /// What the badge says about its screen.
    public mutating func seen(lit: Bool) { dark = !lit }
    public var open: Bool { due && dark == false }
    public var held: Bool { due && dark == true }
}
