import Foundation
import CoreBluetooth
let file=NSTemporaryDirectory() + "Tether-BLECheck-mac.log"
FileManager.default.createFile(atPath:file, contents:Data())
let out=FileHandle(forWritingAtPath:file)!
let start=Date()
func log(_ msg:String){out.write(Data((String(format:"%.2f ",Date().timeIntervalSince(start))+msg+"\n").utf8))}
class Host:NSObject,CBPeripheralManagerDelegate {
 let id=CBUUID(string:"2C476B04-FAC4-4412-90C0-6694EDB69A0E")
 var manager:CBPeripheralManager!
 func peripheralManagerDidUpdateState(_ p:CBPeripheralManager) {
  log("Bluetooth \(p.state.rawValue)")
  guard p.state == .poweredOn else { return }
  let s=CBMutableService(type:id,primary:true)
  s.characteristics=[CBMutableCharacteristic(type:CBUUID(string:"37DD541B-8773-451E-A4DD-B0FBD7736280"),properties:[.read],value:Data([37]),permissions:[.readable])]
  p.add(s)
 }
 func peripheralManager(_ p:CBPeripheralManager,didAdd service:CBService,error:Error?){
  if error==nil {p.startAdvertising([CBAdvertisementDataServiceUUIDsKey:[id]])} else { log("add failed") }
 }
 func peripheralManagerDidStartAdvertising(_ p:CBPeripheralManager,error:Error?){log("advertising \(error == nil)")}
 func peripheralManager(_ p:CBPeripheralManager,didReceiveRead r:CBATTRequest){
  log("read");r.value=Data([37]);p.respond(to:r,withResult:.success)
 }
}
let h=Host()
h.manager=CBPeripheralManager(delegate:h,queue:nil)
RunLoop.main.run(until:Date().addingTimeInterval(250))
h.manager.stopAdvertising()
h.manager.removeAllServices()
