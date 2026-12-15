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
        if state.isConnected { connects += 1 }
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
let app = TetherLink(store: Store())
let check = Check()
app.delegate = check
let code = PairingCode.parse(try! String(contentsOfFile:"test9/qr.txt",encoding:.utf8))!
precondition(code.lan == ["127.0.0.1"])
precondition(!PairingCode.privateHost("8.8.8.8"))
precondition(PairingCode.privateHost("192.168.44.1"))
app.pair(with:code)
DispatchQueue.main.asyncAfter(deadline:.now()+18) { exit(2) }
dispatchMain()
