package app.tether.blechecklocal;
import android.app.Activity;
import android.bluetooth.*;
import android.bluetooth.le.*;
import android.os.*;
import android.widget.TextView;
import java.util.*;
public class Check extends Activity {
 static final UUID S=UUID.fromString("2C476B04-FAC4-4412-90C0-6694EDB69A0E"), C=UUID.fromString("37DD541B-8773-451E-A4DD-B0FBD7736280");
 Handler h=new Handler(Looper.getMainLooper());
 BluetoothLeScanner scanner;
 BluetoothGatt conn;
 TextView text;
 boolean done;
 long since;
 void note(String s){android.util.Log.i("BLECheckLocal",s);h.post(()->text.append("\n"+s));}
 public void onCreate(Bundle b){
  super.onCreate(b);text=new TextView(this);text.setPadding(45,150,45,20);text.setText("BLECheck — Mac link test");setContentView(text);
  if(checkSelfPermission("android.permission.BLUETOOTH_SCAN")!=0||checkSelfPermission("android.permission.BLUETOOTH_CONNECT")!=0)
   requestPermissions(new String[]{"android.permission.BLUETOOTH_SCAN","android.permission.BLUETOOTH_CONNECT"},1);
  else scan();
 }
 public void onRequestPermissionsResult(int code,String[] p,int[] r){if(r.length==2&&r[0]==0&&r[1]==0)scan();else note("Permission unavailable");}
 void scan(){if(done)return;note("Scanning");scanner=getSystemService(BluetoothManager.class).getAdapter().getBluetoothLeScanner();
 scanner.startScan(Collections.singletonList(new ScanFilter.Builder().setServiceUuid(new ParcelUuid(S)).build()),new ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build(),sc);}
 ScanCallback sc=new ScanCallback(){
 public void onScanFailed(int code){note("Scan failed "+code);}
 public void onScanResult(int t,ScanResult r){if(done||conn!=null)return;scanner.stopScan(this);note("Found");conn=r.getDevice().connectGatt(Check.this,false,cb,BluetoothDevice.TRANSPORT_LE);}
 };
 BluetoothGattCallback cb=new BluetoothGattCallback(){
 public void onConnectionStateChange(BluetoothGatt g,int status,int state){h.post(()->{
 if(done||conn!=g)return;
 if(state==2){since=SystemClock.elapsedRealtime();note("Connected");g.discoverServices();}
 else if(state==0){note("Lost "+status+" after "+(SystemClock.elapsedRealtime()-since)+" ms");g.close();conn=null;h.postDelayed(()->scan(),1200);}
 });}
 public void onServicesDiscovered(BluetoothGatt g,int status){h.post(()->{
 if(done||conn!=g)return;
 BluetoothGattService svc=g.getService(S);
 if(svc==null){note("Service missing");return;}
 note("Service ready");g.readCharacteristic(svc.getCharacteristic(C));});}
 public void onCharacteristicRead(BluetoothGatt g,BluetoothGattCharacteristic c,byte[] v,int status){h.post(()->{
 if(done||conn!=g)return;note("Read "+(status==0&&v.length==1&&v[0]==37)+" at "+(SystemClock.elapsedRealtime()-since));
 h.postDelayed(()->{if(!done&&conn==g)g.readCharacteristic(c);},8000);});}
 };
 public void onDestroy(){done=true;h.removeCallbacksAndMessages(null);if(scanner!=null)scanner.stopScan(sc);if(conn!=null)conn.close();super.onDestroy();}
}
