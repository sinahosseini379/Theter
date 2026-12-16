import app.tether.core.*;
import app.tether.core.Record;
import java.io.*;
import java.util.Base64;
import java.net.*;
import java.nio.file.*;
class Phone {
static Record read(DataInputStream s)throws Exception{int n=s.readUnsignedShort();return new Record(s.readUnsignedByte(),s.readNBytes(n-1));}
static String enc(byte[] b){return Base64.getUrlEncoder().withoutPadding().encodeToString(b);}
public static void main(String[] args)throws Exception{
var key=P256.INSTANCE.generate();var token=new byte[16];new java.security.SecureRandom().nextBytes(token);
var address=(Inet4Address)InetAddress.getByName("192.168.1.23");
var hints=app.tether.link.RoutePacket.INSTANCE;
var testKey=new byte[32];
var routes=java.util.List.of(address,(Inet4Address)InetAddress.getByName("10.0.0.5"));
Files.write(Path.of("test9/routes.bin"),hints.seal(testKey,routes));
try(var server=new ServerSocket(41783,1,InetAddress.getByName("127.0.0.1"))){
server.setSoTimeout(20000);
Files.writeString(Path.of("test9/qr.txt"),"tether://pair?c="+enc(P256.INSTANCE.encode(key.getPublic()))+"."+enc(token)+".Uzg&lan=127.0.0.1");
byte[] peer=null;
for(int i=0;i<2;i++)try(var s=server.accept()){
s.setSoTimeout(5000);var in=new DataInputStream(s.getInputStream());var out=s.getOutputStream();
var hs=new PeripheralHandshake(key.getPrivate(),P256.INSTANCE.generate(),java.security.SecureRandom.getSeed(16));
out.write(hs.receiveHello(read(in),peer,i==0?token:null).encoded());
var pair=hs.receiveFinish(read(in));peer=hs.getHello().getStaticKey();
var shared=P256.INSTANCE.ecdh(key.getPrivate(),peer);
var proof=hints.challenge(shared,new byte[16]);
var route=hints.seal(shared,routes);
Files.writeString(Path.of("test9/paired.txt"),enc(proof)+"."+enc(route));
out.write(pair.getSecond().encoded());
var session=pair.getFirst();var request=session.open(read(in));
if(!new String(request.getSecond()).contains("s8.voice"))throw new Exception("bad request");
if(i==1){
var ip=InetAddress.getByName("127.0.0.1");
try(var udp=new DatagramSocket(0,ip)){
udp.setSoTimeout(3500);
var key2=java.security.SecureRandom.getSeed(32);
var box=new app.tether.link.VoiceBox(key2,1);
String offer="{\"t\":\"s8.offer\",\"b\":{\"ip\":\"127.0.0.1\",\"port\":"+udp.getLocalPort()+",\"key\":\""+Base64.getEncoder().encodeToString(key2)+"\"}}";
out.write(session.seal(Proto.CH_CONTROL,offer.getBytes()).encoded());
var packet=new DatagramPacket(new byte[1500],1500);
for(int type:new int[]{0,2,3}){
packet.setLength(1500);udp.receive(packet);
byte[] msg=box.open(java.util.Arrays.copyOf(packet.getData(),packet.getLength()));
if(msg[0]!=type)throw new AssertionError();
if(type==3){if(!java.util.Arrays.equals(msg,new byte[]{3,1,0,1,44}))throw new AssertionError();break;}
var resp=box.seal(type==0?new byte[]{1}:new byte[]{3,1,0,1,44});
udp.send(new DatagramPacket(resp,resp.length,packet.getSocketAddress()));
}
System.out.println("PASS authenticated UDP and frame echo");
}
Thread.sleep(4600);
byte[] fallback=new byte[]{1,0,2,46};
out.write(session.seal(Proto.CH_AUDIO,fallback).encoded());
var got=session.open(read(in));
if(got.getFirst()!=Proto.CH_AUDIO || !java.util.Arrays.equals(got.getSecond(),fallback))throw new AssertionError();
System.out.println("PASS audio fallback via TCP");
}
out.write(session.seal(Proto.CH_CONTROL,"{\"t\":\"s8.pass\",\"b\":{}}".getBytes()).encoded());Thread.sleep(150);
}
}
}}
