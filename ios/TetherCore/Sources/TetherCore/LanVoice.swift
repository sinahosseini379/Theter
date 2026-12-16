import Foundation
import CryptoKit
import Network

struct VoiceOffer: Codable {
    let ip: String
    let port: UInt16
    let key: Data
    let repair: Bool?
}

// Confined to TetherLink.queue. Separate nonce prefixes for phone and client.
final class LanVoice {
    private var connection: NWConnection?
    private let queue: DispatchQueue
    private let endpoint: NWEndpoint
    private let repair: Bool
    private var previous: Data?
    private var lastSent = 0.0
    private var started = 0.0
    private var attempts = 0
    private var count = 0
    var calling = false {
        didSet {
            guard calling != oldValue else { return }
            previous = nil
            if calling { count = 0 } else { log("S8 v10: received \(count) UDP audio packets") }
            schedule()
        }
    }
    private func schedule() {
        timer?.schedule(deadline: .now(), repeating: .milliseconds(calling ? 30 : 1000), leeway: .milliseconds(calling ? 3 : 10))
    }
    private let key: SymmetricKey
    private var tx: UInt64 = 0
    private var rx: UInt64 = 0
    private var heard: TimeInterval = -100
    private var timer: DispatchSourceTimer?
    private let frame: (AudioFrame) -> Void
    private let log: (String) -> Void
    var ready: Bool { ProcessInfo.processInfo.systemUptime - heard < 3.5 }

    init?(_ offer: VoiceOffer, queue: DispatchQueue, log: @escaping (String) -> Void, frame: @escaping (AudioFrame) -> Void) {
        guard let ip = IPv4Address(offer.ip), let port = NWEndpoint.Port(rawValue: offer.port), offer.port != 0, offer.key.count == 32 else { return nil }
        let a = Array(ip.rawValue)
        guard a[0] == 10 || (a[0] == 172 && (16...31).contains(a[1])) || (a[0] == 192 && a[1] == 168) else { return nil }
        repair = offer.repair == true
        self.log = log
        self.frame = frame
        key = SymmetricKey(data: offer.key)
        self.queue = queue
        endpoint = .hostPort(host: .ipv4(ip), port: port)
        connect()
    }

    private func connect() {
        let params = NWParameters.udp
        params.serviceClass = .interactiveVoice
        params.prohibitedInterfaceTypes = [.cellular]
        let c = NWConnection(to: endpoint, using: params)
        connection = c
        c.stateUpdateHandler = { [weak self, weak c] state in
            guard let self, let c, self.connection === c else { return }
            switch state {
            case .ready:
                self.started = ProcessInfo.processInfo.systemUptime
                self.read()
                let clock = DispatchSource.makeTimerSource(queue: self.queue)
                self.timer = clock
                self.schedule()
                clock.setEventHandler { [weak self] in
                    guard let self else { return }
                    if ProcessInfo.processInfo.systemUptime - max(self.heard, self.started) > 4 {
                        self.retry()
                    } else { self.send(Data([0])) }
                }
                clock.resume()
            case .failed, .waiting: self.retry()
            default: break
            }
        }
        c.start(queue: queue)
    }

    // Keep counters across socket changes. The session key has not changed.
    private func retry() {
        guard let old = connection else { return }
        connection = nil
        old.cancel()
        heard = -100
        timer?.cancel()
        timer = nil
        attempts = min(5, attempts + 1)
        if attempts == 1 { log("S8 v10: UDP retry, TCP fallback") }
        queue.asyncAfter(deadline: .now() + (calling ? 0.5 : Double(attempts))) { [weak self] in self?.connect() }
    }
    deinit { timer?.cancel(); connection?.cancel() }
    private func send(_ data: Data) {
        tx += 1
        var bytes = Data([0,0,0,2])
        withUnsafeBytes(of: tx.bigEndian) { bytes.append(contentsOf: $0) }
        guard let nonce = try? AES.GCM.Nonce(data: bytes),
              let packet = try? AES.GCM.seal(data, using: key, nonce: nonce).combined else { return }
        connection?.send(content: packet, completion: .idempotent)
    }
    func audio(_ data: Data) -> Bool {
        guard ready else { previous = nil; return false }
        let now = ProcessInfo.processInfo.systemUptime
        // A single lost UDP datagram can be repaired from its successor without a retransmission.
        if repair, calling, let prior = previous, now - lastSent < 0.060,
           prior.count + data.count <= 1400,
           let a = AudioFrame.parse(prior), let b = AudioFrame.parse(data),
           a.codec == b.codec, a.seq &+ 1 == b.seq {
            var packet = Data([4])
            packet.appendBE(UInt16(prior.count))
            packet.append(prior)
            packet.append(data)
            send(packet)
        } else { send(Data([3]) + data) }
        previous = repair && calling ? data : nil
        lastSent = now
        return true
    }
    private func read() {
        guard let c = connection else { return }
        c.receiveMessage { [weak self, weak c] data, _, _, error in
            guard let self, let c, self.connection === c else { return }
            if let data { self.accept(data) }
            if error == nil { self.read() } else { self.retry() }
        }
    }
    private func accept(_ data: Data) {
        guard (29...1500).contains(data.count), data.prefix(4) == Data([0,0,0,1]) else { return }
        let counter = data.dropFirst(4).prefix(8).reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        guard counter > rx, let box = try? AES.GCM.SealedBox(combined: data),
              let body = try? AES.GCM.open(box, using: key) else { return }
        rx = counter
        if body.first == 1 {
            if !ready { log("S8 v10: authenticated UDP ready") }
            attempts = 0
            heard = ProcessInfo.processInfo.systemUptime
            send(Data([2]))
        } else if body.first == 3, let audio = AudioFrame.parse(Data(body.dropFirst())) {
            count += 1
            if count == 1 { log("S8 v10: UDP audio arriving") }
            frame(audio)
        }
    }
}
