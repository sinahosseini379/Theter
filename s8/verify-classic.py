"""Verify the experimental build's Bluetooth method references without exposing device data."""
import zipfile,sys,re,hashlib,struct
fn=sys.argv[1]
calls=set()
with zipfile.ZipFile(fn) as z:
    assert z.testzip() is None
    for name in z.namelist():
        if not re.fullmatch(r'classes\d*\.dex',name):continue
        data=z.read(name)
        def table(offset,fmt):
            n,pos=struct.unpack_from('<II',data,offset)
            return struct.iter_unpack('<'+fmt,data[pos:pos+n*struct.calcsize('<'+fmt)])
        def string_at(i):
            while data[i]&128:i+=1
            return data[i+1:data.index(b'\0',i+1)]
        strings=[string_at(i) for i, in table(56,'I')]
        types=[strings[i] for i, in table(64,'I')]
        for t,_,k in table(88,'HHI'):
            if types[t].startswith(b'Landroid/bluetooth/'):
                calls.add(strings[k].decode('ascii'))
assert {'openGattServer','listenUsingInsecureL2capChannel'} <= calls, calls
assert not {'requestConnectionPriority'} & calls, calls
if '--reverse-wake' in sys.argv[2:]:
    assert {'connectGatt','discoverServices','readCharacteristic','writeCharacteristic'} <= calls, calls
else:
    assert 'setPreferredPhy' not in calls and 'readPhy' in calls and 'connectGatt' not in calls, calls
print('PASS',hashlib.sha256(open(fn,'rb').read()).hexdigest())
