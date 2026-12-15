import Foundation
import CryptoKit
import Network

struct VoiceOffer: Codable {
    let ip: String
    let port: UInt16
    let key: Data
}

// Confined to TetherLink.queue. Separate nonce prefixes for phone and client.
final class LanVoice {
    private let connection: NWConnection
    private let key: SymmetricKey
    private var tx: UInt64 = 0
    private var rx: UInt64 = 0
    private var heard: TimeInterval = -100
    private var timer: DispatchSourceTimer?
    private let frame: (AudioFrame) -> Void
    private let log: (String) -> Void
    private var ready: Bool { ProcessInfo.processInfo.systemUptime - heard < 3.5 }

    init?(_ offer: VoiceOffer, queue: DispatchQueue, log: @escaping (String) -> Void, frame: @escaping (AudioFrame) -> Void) {
        guard let ip = IPv4Address(offer.ip), let port = NWEndpoint.Port(rawValue: offer.port), offer.port != 0, offer.key.count == 32 else { return nil }
        let a = Array(ip.rawValue)
        guard a[0] == 10 || (a[0] == 172 && (16...31).contains(a[1])) || (a[0] == 192 && a[1] == 168) else { return nil }
        self.log = log
        self.frame = frame
        key = SymmetricKey(data: offer.key)
        let params = NWParameters.udp
        params.prohibitedInterfaceTypes = [.cellular]
        connection = NWConnection(host: .ipv4(ip), port: port, using: params)
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.read()
                let clock = DispatchSource.makeTimerSource(queue: queue)
                self.timer?.cancel()
                self.timer = clock
                clock.schedule(deadline: .now(), repeating: 1)
                clock.setEventHandler { [weak self] in self?.send(Data([0])) }
                clock.resume()
            case .failed, .waiting:
                self.heard = -100
                self.timer?.cancel()
                self.log("S8 v6: local network unavailable, Bluetooth fallback")
            default: break
            }
        }
        connection.start(queue: queue)
    }
    deinit { timer?.cancel(); connection.cancel() }
    private func send(_ data: Data) {
        tx += 1
        var bytes = Data([0,0,0,2])
        withUnsafeBytes(of: tx.bigEndian) { bytes.append(contentsOf: $0) }
        guard let nonce = try? AES.GCM.Nonce(data: bytes),
              let packet = try? AES.GCM.seal(data, using: key, nonce: nonce).combined else { return }
        connection.send(content: packet, completion: .idempotent)
    }
    func audio(_ data: Data) -> Bool {
        guard ready else { return false }
        send(Data([3]) + data)
        return true
    }
    private func read() {
        connection.receiveMessage { [weak self] data, _, _, error in
            guard let self else { return }
            if let data { self.accept(data) }
            if error == nil { self.read() } else { self.heard = -100 }
        }
    }
    private func accept(_ data: Data) {
        guard (29...1500).contains(data.count), data.prefix(4) == Data([0,0,0,1]) else { return }
        let counter = data.dropFirst(4).prefix(8).reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        guard counter > rx, let box = try? AES.GCM.SealedBox(combined: data),
              let body = try? AES.GCM.open(box, using: key) else { return }
        rx = counter
        if body.first == 1 {
            if !ready { log("S8 v6: authenticated UDP ready") }
            heard = ProcessInfo.processInfo.systemUptime
            send(Data([2]))
        } else if body.first == 3, let audio = AudioFrame.parse(Data(body.dropFirst())) {
            frame(audio)
        }
    }
}
