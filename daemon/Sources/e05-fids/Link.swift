import CoreBluetooth
import FIDSCore
import Foundation

/// Keeps one badge connected and uploads whatever `compose` returns. Everything runs on the main queue.
final class Link: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let service = CBUUID(string: "C2E6FD00-E966-1000-8000-BEF9C223DF6A")
    static let notify = CBUUID(string: "C2E6FD01-E966-1000-8000-BEF9C223DF6A")
    static let write = CBUUID(string: "C2E6FD02-E966-1000-8000-BEF9C223DF6A")

    /// Gets the number of flights the badge can hold, and the Chinese characters it can draw.
    var compose: (Int, Set<Character>, Bool, Int) -> Data? = { _, _, _, _ in nil }
    /// Brightness and volume, for badges that take them.
    var settings: () -> Data? = { nil }
    var onRefresh: () -> Void = {}
    var onReady: () -> Void = {}
    var onDiag: (Data) -> Void = { _ in }
    var onState: (String) -> Void = { _ in }
    var onAccepted: () -> Void = {}
    var onFound: (String) -> Void = { _ in }
    /// A Bluetooth name from the configuration. Empty uses `bound`.
    var wanted = ""
    /// Anyone may write to a badge, so keep to one instead of taking over a neighbour's.
    var bound: UUID?
    private(set) var current: UUID?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    /// The badge that macOS is to connect as soon as it hears it.
    private var awaited: CBPeripheral?
    private var input: CBCharacteristic?
    private var room = 24, tunable = false, font = Set<Character>(), stops = false, longest = 5
    private var parser = Wire.Parser()
    private(set) var ready = false
    private var queue = [Data]()
    private var uploading = false, again = false
    private var timer: DispatchWorkItem?
    private var rejected: [UUID: Date] = [:]
    private var seen: [UUID: String] = [:]
    private var heard = false
    private var serial: UInt8 = 0

    func start() { central = CBCentralManager(delegate: self, queue: .main) }
    /// The advertised name. CoreBluetooth's own name can be a cached one from older firmware.
    private(set) var name = ""

    func push() {
        guard ready else { return }
        if uploading { again = true } else { upload() }
    }
    func requestDiag() { if ready, !uploading { send([Wire.frame(Wire.Command.diag, serial: next())]) } }

    // MARK: central

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        switch c.state {
        case .poweredOn: scan()
        case .unauthorized: onState("no Bluetooth permission, allow it in System Settings > Privacy & Security > Bluetooth")
        case .poweredOff: reset(); onState("Bluetooth is off")
        case .unsupported: onState("this Mac has no usable Bluetooth LE")
        default: reset()
        }
    }

    private func scan() {
        guard central.state == .poweredOn, peripheral == nil else { return }
        onState("searching")
        // Ask for a known badge at once. The request has no deadline, so with a weak signal no
        // advertisement is wasted. The scan goes on, it makes the Mac listen more often.
        if wanted.isEmpty, let bound, rejected[bound].map({ $0 <= Date() }) ?? true,
           let p = central.retrievePeripherals(withIdentifiers: [bound]).first { ask(p) }
        central.scanForPeripherals(withServices: [Self.service], options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
        // The scan already filters on our service. The name is no proof: after one connection
        // macOS may report the cached GAP name instead of the advertised one.
        let advertised = ad[CBAdvertisementDataLocalNameKey] as? String
        let name = advertised ?? p.name ?? "badge"
        guard peripheral == nil else { return }
        if seen[p.identifier] != name { seen[p.identifier] = name; onFound("found \(name), advertised name \(advertised ?? "none"), signal \(rssi)") }
        guard mine(p) else { return }
        if let t = rejected[p.identifier], t > Date() { return }
        self.name = name
        if awaited != p { ask(p) }
        if !heard { heard = true; onState("connecting to \(name)") }
    }
    private func mine(_ p: CBPeripheral) -> Bool {
        wanted.isEmpty ? bound == nil || bound == p.identifier : (seen[p.identifier] ?? p.name) == wanted
    }
    private func ask(_ p: CBPeripheral) {
        if let old = awaited, old != p { awaited = nil; central.cancelPeripheralConnection(old) }
        awaited = p
        central.connect(p)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        // The configuration may name another badge by now.
        guard p == awaited, mine(p) else { if p == awaited { awaited = nil }; return c.cancelPeripheralConnection(p) }
        c.stopScan()
        awaited = nil
        peripheral = p
        name = seen[p.identifier] ?? p.name ?? "badge"
        current = p.identifier
        p.delegate = self
        expect("service discovery", 15)
        p.discoverServices([Self.service])
    }
    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { lost(p, error) }
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { lost(p, error) }

    private func lost(_ p: CBPeripheral, _ error: Error?) {
        guard p == peripheral || p == awaited else { return }
        central.stopScan()
        reset()
        onState("disconnected" + (error.map { ": \($0.localizedDescription)" } ?? ""))
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.scan() }
    }
    private func reset() {
        timer?.cancel(); timer = nil
        peripheral?.delegate = nil
        peripheral = nil; awaited = nil; heard = false; input = nil; ready = false
        queue = []; uploading = false; again = false
        parser = Wire.Parser()
    }

    /// Every step has a deadline: a silent badge is dropped and found again.
    private func expect(_ what: String, _ seconds: Double) {
        timer?.cancel()
        let t = DispatchWorkItem { [weak self] in
            guard let self, let p = self.peripheral else { return }
            self.onState("no answer: \(what)")
            self.central.cancelPeripheralConnection(p)
        }
        timer = t
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: t)
    }

    // MARK: peripheral

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = p.services?.first(where: { $0.uuid == Self.service }) else { return central.cancelPeripheralConnection(p) }
        p.discoverCharacteristics([Self.notify, Self.write], for: s)
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard let out = s.characteristics?.first(where: { $0.uuid == Self.notify }),
              let w = s.characteristics?.first(where: { $0.uuid == Self.write }) else { return central.cancelPeripheralConnection(p) }
        input = w
        p.setNotifyValue(true, for: out)
    }
    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard error == nil, c.isNotifying else { return central.cancelPeripheralConnection(p) }
        expect("hello", 8)
        send([Wire.frame(Wire.Command.hello, serial: next())])
    }
    func peripheralIsReady(toSendWriteWithoutResponse p: CBPeripheral) { drain() }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard c.uuid == Self.notify, let value = c.value else { return }
        for (command, body) in parser.feed(value) {
            switch command {
            case Wire.Command.hello where body.count >= 2:
                timer?.cancel()
                guard body[body.startIndex] == 2 else { onState("badge speaks protocol \(body[body.startIndex]), this daemon needs 2: update the badge firmware"); reject(); return }
                room = Int(body[body.startIndex + 1])
                tunable = body.count >= 3 && body[body.startIndex + 2] & 1 != 0
                font = Wire.font(hello: body)
                stops = Wire.stops(hello: body)
                longest = Wire.longest(hello: body)
                ready = true
                if let real = peripheral?.name { name = real }
                onState("connected to \(name)")
                if tunable, let s = settings() { send([s]) }
                push()
                onReady()
            case Wire.Command.begin, Wire.Command.data:
                if body.first != 0 { failed(body.first) }
            case Wire.Command.commit:
                timer?.cancel()
                uploading = false
                if body.first == 0 { onAccepted() } else { failed(body.first) }
                if peripheral != nil, again { again = false; push() }
            case Wire.Command.diag: onDiag(body)
            case Wire.Command.refresh: onRefresh()
            default: break
            }
        }
    }

    private func failed(_ code: UInt8?) {
        let text = ["ok", "length", "state", "checksum", "content", "unknown command"]
        onState("badge refused the upload: \(code.flatMap { Int($0) < text.count ? text[Int($0)] : nil } ?? "?")")
        reject(minutes: 1)
    }
    private func reject(minutes: Double = 10) {
        guard let p = peripheral else { return }
        rejected[p.identifier] = Date().addingTimeInterval(minutes * 60)
        central.cancelPeripheralConnection(p)
    }

    // MARK: sending

    private func next() -> UInt8 { serial &+= 1; return serial }
    private func upload() {
        guard let p = peripheral, let payload = compose(room, font, stops, longest) else { return }
        uploading = true
        let packet = min(244, p.maximumWriteValueLength(for: .withoutResponse))
        expect("upload", 20)
        // The badge ignores settings it already has, so they simply go along every time.
        send((tunable ? settings().map { [$0] } ?? [] : []) + Wire.upload(payload, chunk: packet - 8))
    }
    private func send(_ frames: [Data]) {
        guard let p = peripheral else { return }
        let packet = max(20, min(244, p.maximumWriteValueLength(for: .withoutResponse)))
        for f in frames {
            for at in stride(from: 0, to: f.count, by: packet) { queue.append(Data(f[at..<min(at + packet, f.count)])) }
        }
        drain()
    }
    private func drain() {
        guard let p = peripheral, let input else { return }
        while !queue.isEmpty, p.canSendWriteWithoutResponse { p.writeValue(queue.removeFirst(), for: input, type: .withoutResponse) }
    }
}
