import Foundation
for period in [20,100,160,300,500,700] {
 for v7 in [true] {
 let p=PlayoutBuffer(rate:16000,hiPercentile:v7 ? 0.98 : 0.998,burstMode:v7)
 var out=[Float](repeating:0,count:160)
 var frame=0
 let speech=(0..<320).map { Int16(sin(Double($0)*0.061)*9000) }
 let quiet=[Int16](repeating:0,count:320)
 for t in stride(from:0,to:60000,by:10) {
 if t % 2000 >= period || t == 0 {
 while frame*20 <= t {
 p.push(frame%50<44 ? speech : quiet,at:UInt64(t+1000)*1000000)
 frame+=1
 }
 }
 _=p.pull(into:&out,count:160)
 }
 print(period,v7,Int(p.meanBuffered/16),p.concealedSamples/16,p.underruns,p.speechTrimmed/16)
 }
}
