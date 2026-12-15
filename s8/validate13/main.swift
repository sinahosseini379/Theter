import Foundation
for rate in [8000,16000,24000,48000] {
 let p=PlayoutBuffer(rate:Double(rate),hiPercentile:0.98,burstMode:true)
 var out=[Float](repeating:0,count:rate/100)
 var frame=0
 var seed: UInt64 = 8192
 let speech=(0..<(rate/50)).map {Int16(12500 * sin(2 * Double.pi * 200 * Double($0) / Double(rate)))}
 for t in stride(from:0,to:40000,by:10) {
  seed = 6364136223846793005 &* seed &+ 1
  if t % 10000 == 0 {p.reset()}
  if (seed >> 58) < 14 {
   while frame*20 <= t {p.push(speech,at:UInt64(t+1000)*1000000);frame+=1}
  }
  _=p.pull(into:&out,count:out.count)
  precondition(out.allSatisfy { $0.isFinite && abs($0)<=1 })
 }
 precondition(p.compressedSamples > 0)
 print("PASS",rate,p.compressedSamples)
}
