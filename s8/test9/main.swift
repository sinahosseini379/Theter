import Foundation
import CryptoKit
class Store: IdentityStore {
    let priv = P256.KeyAgreement.PrivateKey()
    func staticKey() -> P256.KeyAgreement.PrivateKey { priv }
    var peerKey: Data?
    var peerName: String?
    var peripheralID: UUID?
}
class Check: TetherLinkDelegate {
    var connects = 0
    var frames = 0
    func link(_ link:TetherLink, didChange state:TetherLink.State) {
        if state.isConnected {
            connects += 1
            let values = try! String(contentsOfFile: "test9/paired.txt", encoding: .utf8).split(separator: ".")
            let shared = try! KeySchedule.ecdh(store.staticKey(), store.peerKey!)
            precondition(RoutePacket.challenge(secret: shared, nonce: Data(repeating: 0, count: 16)) == Data(base64URL: String(values[0])))
            let decoded = RoutePacket.open(Data(base64URL: String(values[1]))!, secret: shared)!
            precondition(RoutePacket.candidates(decoded, history: ["8.8.8.8","10.0.0.5","172.16.0.1"]) ==
                         ["192.168.1.23","10.0.0.5","172.16.0.1"])
            print("PASS paired ECDH, hotspot challenge and previous routes")
        }
    }
    func link(_ link:TetherLink,didReceive header:MessageHeader,data:Data) {
        if header.t == "s8.pass" && connects == 2 && frames == 2 { print("PASS pair, encrypted control and resume"); exit(0) }
    }
    func link(_ link:TetherLink,didReceiveAudio frame:AudioFrame) {
        precondition(Int(frame.seq) == frames+1)
        frames += 1
        link.sendAudio(frame)
    }
    func link(_ link:TetherLink,didFail reason:String) { print(reason) }
}
let hints = try Data(contentsOf: URL(fileURLWithPath: "test9/routes.bin"))
let secret = Data(repeating: 0, count: 32)
precondition(RoutePacket.open(hints, secret: secret) == ["192.168.1.23", "10.0.0.5"])
precondition(RoutePacket.open(hints, secret: Data(repeating: 1, count: 32)) == nil)
precondition(RoutePacket.open(Data(hints.dropLast()), secret: secret) == nil)
var tampered = hints
tampered[15] ^= 1
precondition(RoutePacket.open(tampered, secret: secret) == nil)
precondition(RoutePacket.open(tampered + hints, secret: secret)?.first == "192.168.1.23")
print("PASS Android to Swift encrypted route hints, multi-client and tamper rejection")
let store = Store()
let app = TetherLink(store: store)
let check = Check()
app.delegate = check
let code = PairingCode.parse(try! String(contentsOfFile:"test9/qr.txt",encoding:.utf8))!
precondition(code.lan == ["127.0.0.1"])
precondition(!PairingCode.privateHost("8.8.8.8"))
precondition(PairingCode.privateHost("192.168.44.1"))
app.pair(with:code)
DispatchQueue.main.asyncAfter(deadline:.now()+18) { exit(2) }
dispatchMain()
