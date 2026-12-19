#if canImport(CryptoKit)
import Foundation
import CryptoKit

enum RoutePacket {
    static func challenge(secret: Data, nonce: Data) -> Data {
        let key = SymmetricKey(data: SHA256.hash(data: Data("Theter.gateway.v17".utf8) + secret))
        return nonce + Data(HMAC<SHA256>.authenticationCode(for: nonce, using: key))
    }

    static func candidates(_ preferred: [String], history: [String]) -> [String] {
        var seen = Set<String>()
        return Array((preferred + history).filter { PairingCode.privateHost($0) && seen.insert($0).inserted }.prefix(8))
    }

    // Put candidates that share the active Wi-Fi subnet first, preserving order within each group.
    static func prioritize(_ hosts: [String], local: [UInt8], mask: [UInt8]) -> [String] {
        guard local.count == 4, mask.count == 4 else { return hosts }
        let nearby = hosts.filter { host in
            let bytes = host.split(separator: ".").compactMap { UInt8($0) }
            return bytes.count == 4 && (0..<4).allSatisfy { ((bytes[$0] ^ local[$0]) & mask[$0]) == 0 }
        }
        return nearby + hosts.filter { !nearby.contains($0) }
    }

    static func open(_ packet: Data, secret: Data) -> [String]? {
        guard !packet.isEmpty, packet.count <= 480, packet.count % 40 == 0 else { return nil }
        let key = SymmetricKey(data: SHA256.hash(data: Data("Theter.routes.v16".utf8) + secret))
        for i in stride(from: 0, to: packet.count, by: 40) {
            guard let box = try? AES.GCM.SealedBox(combined: packet.subdata(in: i..<i+40)),
                  let plain = try? AES.GCM.open(box, using: key) else { continue }
            return stride(from: 0, to: 12, by: 4).compactMap { offset in
                let ip = plain[offset..<offset+4].map { String($0) }.joined(separator: ".")
                return PairingCode.privateHost(ip) ? ip : nil
            }
        }
        return nil
    }
}
#endif

#if os(iOS)
import Darwin
import CoreBluetooth
import Network

/// BLE only wakes the app and carries encrypted route hints. The normal TCP handshake
/// still proves the peer identity before any status, call or message is accepted.
final class RouteDiscovery: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate, CBPeripheralManagerDelegate {
    private static let reverseService = CBUUID(string: "FC579618-93FB-4570-8DCB-825BD830BFA2")
    private static let reverseChannel = CBUUID(string: "FB510800-4CA2-4E31-B22F-9ADA0D91029A")
    private var advertiser: CBPeripheralManager!
    private var proof = Data()
    private var partial: (UUID, Date, Data)?
    private var recent = [Data]()
    private var receivedReverse = false
    private var forwardAllowed = false
    private var direct = false
    func setDirect(_ enabled:Bool) {
        direct = enabled
        if enabled {
            setupGeneration += 1
            awaitingAdvertisement = false
            if central.state == .poweredOn {
                central.stopScan()
                if let peer { central.cancelPeripheralConnection(peer) }
            }
            peer = nil
            verified = false
        } else if active {
            if forwardAllowed { scan() } else { armRecoveryScan() }
        }
    }
    private var reversePeer: UUID?
    private var awaitingAdvertisement = false

    // A locked phone may be invisible to Android after its adapter restarts.
    // Listen for the Android service without competing for a second GATT connection.
    private func armRecoveryScan() {
        guard active, !direct, !forwardAllowed, central.state == .poweredOn,
              !awaitingAdvertisement, peer == nil else { return }
        awaitingAdvertisement = true
        central.scanForPeripherals(withServices: [TetherUUID.service])
        log("BLE: awaiting recovery advertisement")
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral,
                           didUnsubscribeFrom characteristic: CBCharacteristic) {
        guard characteristic.uuid == Self.reverseChannel, central.identifier == reversePeer else { return }
        reversePeer = nil
        armRecoveryScan()
    }
    private func startReverse() {
        advertiser = CBPeripheralManager(delegate: self, queue: queue,
            options: [CBPeripheralManagerOptionShowPowerAlertKey: false])
        queue.asyncAfter(deadline: .now() + 100) { [weak self] in self?.resumeForward() }
    }
    private func resumeForward() {
        guard active, !forwardAllowed, !receivedReverse else { return }
        awaitingAdvertisement = false
        forwardAllowed = true
        scan()
    }
    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        guard active, peripheral.state == .poweredOn else { return }
        let service = CBMutableService(type: Self.reverseService, primary: true)
        service.characteristics = [CBMutableCharacteristic(type: Self.reverseChannel, properties: [.read, .write, .notify],
            value: nil, permissions: [.readable, .writeable])]
        peripheral.add(service)
    }
    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        guard active, error == nil else { resumeForward(); return }
        peripheral.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [Self.reverseService]])
    }
    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        if characteristic.uuid == Self.reverseChannel { log("BLE: receipt subscription active") }
    }
    func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        log("BLE: reverse " + (error?.localizedDescription ?? "advertising"))
        if error != nil { resumeForward() }
    }
    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        guard active, request.characteristic.uuid == Self.reverseChannel,
              let raw = store.peerKey, let key = try? P256.KeyAgreement.PublicKey(x963Representation: raw),
              let secret = try? store.staticKey().sharedSecretFromKeyAgreement(with: key) else {
            peripheral.respond(to: request, withResult: .readNotPermitted); return
        }
        if request.offset == 0 {
            let nonce = withUnsafeBytes(of: UUID().uuid) { Data($0) }
            proof = RoutePacket.challenge(secret: secret.withUnsafeBytes { Data($0) }, nonce: Data("BLE".utf8) + nonce).dropFirst(3)
            log("BLE: reverse challenge")
        }
        guard request.offset <= proof.count else { peripheral.respond(to: request, withResult: .invalidOffset); return }
        request.value = Data(proof.dropFirst(request.offset))
        peripheral.respond(to: request, withResult: .success)
    }
    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        guard let first = requests.first else { return }
        var packet = Data()
        for request in requests {
            guard active, request.characteristic.uuid == Self.reverseChannel, request.offset == packet.count,
                  let part = request.value, part.count + packet.count <= 40 else {
                peripheral.respond(to: first, withResult: .invalidOffset); return
            }
            packet.append(part)
        }
        if packet.count == 20 {
            let previous = partial
            partial = (first.central.identifier, Date(), packet)
            guard let (source, time, prefix) = previous, source == first.central.identifier,
                  Date().timeIntervalSince(time) < 10, decode(prefix + packet) != nil else {
                peripheral.respond(to: first, withResult: .success)
                return
            }
            packet = prefix + packet
            partial = nil
        }
        guard packet.count == 40, !recent.contains(packet), let routes = decode(packet) else {
            peripheral.respond(to: first, withResult: .unlikelyError); return
        }
        peripheral.respond(to: first, withResult: .success)
        recent.append(packet)
        if recent.count > 32 { recent.removeFirst() }
        receivedReverse = true
        reversePeer = first.central.identifier
        awaitingAdvertisement = false
        // Confirm processing only after both fragments authenticate. Echo part of the
        // random GCM nonce so the sender can match the receipt with the correct write.
        if let channel = first.characteristic as? CBMutableCharacteristic,
           channel.subscribedCentrals?.contains(where: { $0.identifier == first.central.identifier }) == true {
            if !peripheral.updateValue(Data(packet.prefix(12)), for: channel, onSubscribedCentrals: [first.central]) {
                log("BLE: receipt queue full")
            }
        }
        forwardAllowed = false
        if central.state == .poweredOn {
            central.stopScan()
            if let peer { central.cancelPeripheralConnection(peer) }
        }
        peer = nil
        verified = false
        log("BLE: reverse wake verified")
        onStatus?("آخرین رویداد بلوتوث " + Date().formatted(date: .omitted, time: .standard))
        onRoutes?(routes)
        onWake?()
    }

    private static let routes = CBUUID(string: "E117B0F0-7F6B-4838-A6A0-5B0CB68C2616")
    static func ordered(_ hosts: [String], path: NWPath?) -> [String] {
        guard let path, path.status == .satisfied else { return hosts }
        let names = path.availableInterfaces.filter { $0.type == .wifi }.map(\.name)
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0 else { return hosts }
        defer { freeifaddrs(head) }
        var cursor = head
        while let entry = cursor?.pointee {
            cursor = entry.ifa_next
            guard names.contains(String(cString: entry.ifa_name)), let addr = entry.ifa_addr,
                  addr.pointee.sa_family == AF_INET, let mask = entry.ifa_netmask else { continue }
            func bytes(_ ptr: UnsafeMutablePointer<sockaddr>) -> [UInt8] {
                ptr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                    withUnsafeBytes(of: $0.pointee.sin_addr) { Array($0) }
                }
            }
            return RoutePacket.prioritize(hosts, local: bytes(addr), mask: bytes(mask))
        }
        return hosts
    }

    private let queue: DispatchQueue
    private let store: IdentityStore
    private var central: CBCentralManager!
    private var peer: CBPeripheral?
    private var verified = false
    private var needsAdvertisement = false
    private var setupGeneration = 0
    private var ignored = [UUID: Date]()
    private var gateway: NWConnection?
    private var lastProbe = Date.distantPast
    var log: (String) -> Void = { _ in }
    private var browser: NWBrowser?
    private var active = true
    private var looking = false
    var onRoutes: (([String]) -> Void)?
    var onStatus: ((String) -> Void)?
    var onWake: (() -> Void)?

    init(queue: DispatchQueue, store: IdentityStore, restoreID: String?) {
        self.queue = queue
        self.store = store
        super.init()
        var options: [String: Any] = [CBCentralManagerOptionShowPowerAlertKey: false]
        if let restoreID { options[CBCentralManagerOptionRestoreIdentifierKey] = restoreID }
        central = CBCentralManager(delegate: self, queue: queue, options: options)
        startReverse()
    }

    private func decode(_ data: Data) -> [String]? {
        guard active, let raw = store.peerKey,
              let key = try? P256.KeyAgreement.PublicKey(x963Representation: raw),
              let secret = try? store.staticKey().sharedSecretFromKeyAgreement(with: key) else { return nil }
        return RoutePacket.open(data, secret: secret.withUnsafeBytes { Data($0) })
    }

    func refresh(path: NWPath?, reset: Bool = false) {
        guard active else { return }
        if reset {
            browse(false)
            lastProbe = .distantPast
        }
        browse(true)
        if let peer, verified, let c = peer.services?.flatMap({ $0.characteristics ?? [] })
            .first(where: { $0.uuid == Self.routes }) { peer.readValue(for: c) }
        guard let path, path.status == .satisfied, Date().timeIntervalSince(lastProbe) > 3,
              let raw = store.peerKey, let key = try? P256.KeyAgreement.PublicKey(x963Representation: raw),
              let secret = try? store.staticKey().sharedSecretFromKeyAgreement(with: key) else { return }
        for endpoint in path.gateways {
            guard case .hostPort(let host, _) = endpoint, case .ipv4(let ip) = host,
                  PairingCode.privateHost(ip.rawValue.map { String($0) }.joined(separator: ".")) else { continue }
            lastProbe = Date()
            gateway?.cancel()
            let params = NWParameters.udp
            params.requiredInterfaceType = .wifi
            let conn = NWConnection(host: host, port: 41783, using: params)
            gateway = conn
            let nonce = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
            let query = RoutePacket.challenge(secret: secret.withUnsafeBytes { Data($0) }, nonce: nonce)
            conn.start(queue: queue)
            conn.send(content: query, completion: .idempotent)
            conn.receiveMessage { [weak self, weak conn] data, _, _, _ in
                guard let self, let conn, self.gateway === conn, let data,
                      let addresses = self.decode(data) else { return }
                self.log("S8: hotspot route verified")
                self.onRoutes?(addresses)
            }
            queue.asyncAfter(deadline: .now() + 2) { [weak conn] in conn?.cancel() }
            break
        }
    }

    func browse(_ enabled: Bool) {
        if !enabled { gateway?.cancel(); gateway = nil }
        if enabled && !looking { armRecoveryScan() }
        looking = enabled
        guard enabled && active else { browser?.cancel(); browser = nil; return }
        guard browser == nil else { return }
        let params = NWParameters.tcp
        params.requiredInterfaceType = .wifi
        let b = NWBrowser(for: .bonjourWithTXTRecord(type: "_theter._tcp", domain: "local."), using: params)
        browser = b
        b.browseResultsChangedHandler = { [weak self, weak b] results, _ in
            guard let self, let b, self.browser === b else { return }
            for result in results {
                if case .service(let name, _, _, _) = result.endpoint, name.hasPrefix("S8-"),
                   let data = Data(base64URL: String(name.dropFirst(3).prefix(54))), let hosts = self.decode(data) {
                    self.log("S8: Bonjour name verified")
                    self.onRoutes?(hosts)
                    return
                }
                guard case .bonjour(let txt) = result.metadata else { continue }
                for i in 0..<4 {
                    guard let text = txt.dictionary["r" + String(i)], let packet = Data(base64Encoded: text),
                          let hosts = self.decode(packet) else { continue }
                    self.log("S8: Bonjour TXT verified")
                    self.onRoutes?(hosts)
                    return
                }
            }
        }
        b.stateUpdateHandler = { [weak self, weak b] state in
            guard let self, let b, self.browser === b, case .failed = state else { return }
            b.cancel()
            self.browser = nil
            self.queue.asyncAfter(deadline: .now() + 10) { [weak self] in
                if self?.looking == true { self?.browse(true) }
            }
        }
        b.start(queue: queue)
    }

    func stop() {
        active = false
        if advertiser.state == .poweredOn { advertiser.stopAdvertising(); advertiser.removeAllServices() }
        browse(false)
        if central.state == .poweredOn {
            central.stopScan()
            if let peer { central.cancelPeripheralConnection(peer) }
        }
        peer = nil
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard active else { return }
        log("S8: Bluetooth state " + String(central.state.rawValue))
        guard central.state == .poweredOn else {
            awaitingAdvertisement = false
            peer = nil
            verified = false
            onStatus?(central.state == .unauthorized ? "مجوز بلوتوث داده نشده" : "بلوتوث در دسترس نیست")
            return
        }
        if looking { armRecoveryScan() }
        if let peer, !forwardAllowed {
            self.peer = nil
            central.cancelPeripheralConnection(peer)
            log("BLE: released restored connection")
            return
        }
        if let peer {
            if peer.state == .connected { discover(peer) }
            else if peer.state == .connecting { watchSetup(peer, "restoring") }
            else if peer.state == .disconnected { self.peer = nil; scan() }
        } else { scan() }
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        guard active else { return }
        for p in dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? [] {
            if peer == nil { peer = p; p.delegate = self }
            else { central.cancelPeripheralConnection(p) }
        }
    }

    private func scan() {
        guard active, !direct, forwardAllowed, central.state == .poweredOn, peer == nil else { return }
        // Restart after a rejected peer's cooldown so iOS can deliver it again.
        onStatus?("جست‌وجوی سامسونگ")
        if central.isScanning { central.stopScan() }
        let known = store.peripheralID.flatMap { central.retrievePeripherals(withIdentifiers: [$0]).first }
        let connected = central.retrieveConnectedPeripherals(withServices: [TetherUUID.service])
        if !needsAdvertisement, let p = (connected + [known].compactMap { $0 }).first(where: { (ignored[$0.identifier] ?? .distantPast) < Date() }) {
            attach(p)
        } else {
            log("BLE: scanning for service")
            central.scanForPeripherals(withServices: [TetherUUID.service])
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        if active, awaitingAdvertisement, !forwardAllowed {
            // An advertisement is only a hint. Never trust its identity or addresses.
            awaitingAdvertisement = false
            central.stopScan()
            log("BLE: recovery advertisement, checking session")
            onWake?()
            return
        }
        guard active, !direct, forwardAllowed, peer == nil, (ignored[p.identifier] ?? .distantPast) < Date() else { return }
        log("BLE: advertisement found")
        central.stopScan()
        attach(p)
    }

    private func attach(_ p: CBPeripheral) {
        log("BLE: connecting")
        onStatus?("در حال اتصال به سامسونگ")
        peer = p
        p.delegate = self
        watchSetup(p, "connecting")
        central.connect(p)
        let generation = setupGeneration
        for seconds in [2, 10, 32] {
            queue.asyncAfter(deadline: .now() + .seconds(seconds)) { [weak self, weak p] in
                guard let self, let p, self.peer === p, self.setupGeneration == generation else { return }
                self.log("BLE: pending state " + String(p.state.rawValue))
                if p.state == .connected { self.discover(p) }
            }
        }
    }

    // A cached CBPeripheral can outlive the phone's advertising address.
    // Timeouts must belong to one stage of one attempt, even if iOS reuses p.
    private func watchSetup(_ p: CBPeripheral, _ stage: String) {
        setupGeneration += 1
        let generation = setupGeneration
        queue.asyncAfter(deadline: .now() + 50) { [weak self, weak p] in
            guard let self, let p, self.peer === p, self.setupGeneration == generation else { return }
            self.log("BLE: setup timeout during " + stage)
            self.reject(p)
        }
    }
    private func reject(_ p: CBPeripheral) {
        needsAdvertisement = true
        ignored = ignored.filter { $0.value > Date() }
        ignored[p.identifier] = Date().addingTimeInterval(15)
        central.cancelPeripheralConnection(p)
        peer = nil
        verified = false
        queue.asyncAfter(deadline: .now() + 16) { [weak self] in self?.scan() }
        scan()
    }
    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        log("BLE: didConnect, same object " + String(p === peer))
        guard p.identifier == peer?.identifier else { return }
        peer = p
        p.delegate = self
        discover(p)
    }
    private func discover(_ p: CBPeripheral) {
        verified = false
        watchSetup(p, "service discovery")
        log("BLE: discovering services")
        onStatus?("بررسی سرویس سامسونگ")
        p.discoverServices([TetherUUID.service])
    }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        guard p === peer else { return }
        log("BLE: disconnected " + (error?.localizedDescription ?? ""))
        if !verified { reject(p); return }
        peer = nil
        verified = false
        scan()
    }
    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        centralManager(central, didDisconnectPeripheral: p, error: error)
    }
    func peripheral(_ p: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        if p === peer { discover(p) }
    }
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard p === peer else { return }
        guard error == nil, let service = p.services?.first(where: { $0.uuid == TetherUUID.service }) else {
            log("BLE: " + (error?.localizedDescription ?? "service missing"))
            reject(p)
            return
        }
        log("BLE: service found")
        watchSetup(p, "characteristics")
        p.discoverCharacteristics([Self.routes, TetherUUID.wake], for: service)
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard p === peer else { return }
        guard error == nil, let c = service.characteristics?.first(where: { $0.uuid == Self.routes }) else {
            log("BLE: encrypted route characteristic missing")
            reject(p)
            return
        }
        watchSetup(p, "route verification")
        log("BLE: reading route")
        p.readValue(for: c)
    }
    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard p === peer, verified, c.uuid == TetherUUID.wake else { return }
        if let error { log("BLE: subscription error " + error.localizedDescription); reject(p); return }
        setupGeneration += 1
        log(c.isNotifying ? "S8: BLE wake subscribed" : "S8: BLE wake failed")
        onStatus?(c.isNotifying ? "آمادهٔ دریافت رویداد" : "خطای دریافت رویداد")
        if !c.isNotifying { reject(p) }
        else if let route = c.service?.characteristics?.first(where: { $0.uuid == Self.routes }) {
            needsAdvertisement = false
            store.peripheralID = p.identifier
            p.readValue(for: route)
        }
    }
    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard p === peer else { return }
        let chars = c.service?.characteristics ?? []
        if c.uuid == TetherUUID.wake && verified {
            log("BLE: wake received")
            onStatus?("آخرین رویداد " + Date().formatted(date: .omitted, time: .standard))
            onWake?()
            if let route = chars.first(where: { $0.uuid == Self.routes }) { p.readValue(for: route) }
        } else if c.uuid == Self.routes {
            // The Android listener can take two seconds to refresh its table after a first pairing.
            if !verified, error == nil, c.value?.isEmpty == true {
                let generation = setupGeneration
                queue.asyncAfter(deadline: .now() + 2) { [weak self, weak p] in
                    guard let self, let p, self.peer === p, self.setupGeneration == generation, !self.verified else { return }
                    p.readValue(for: c)
                }
                return
            }
            guard error == nil, let data = c.value, let hosts = decode(data),
                  let wake = chars.first(where: { $0.uuid == TetherUUID.wake }) else {
                log("BLE: route read or verification failed, bytes " + String(c.value?.count ?? 0))
                reject(p)
                return
            }
            if !verified {
                verified = true
                watchSetup(p, "wake subscription")
                p.setNotifyValue(true, for: wake)
                onWake?()
            }
            onRoutes?(hosts)
        }
    }
}
#endif
