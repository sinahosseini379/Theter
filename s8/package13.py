import plistlib,shutil,subprocess,pathlib,zipfile
P=pathlib.Path
app=P('arm/Payload/Tether.app')
res=P('../ios/Tether/Resources')
P('assetout').mkdir(exist_ok=True)
subprocess.run(['xcrun','actool','--compile',str(P('assetout').absolute()),'--platform','iphoneos','--minimum-deployment-target','17.0','--target-device','iphone','--app-icon','AppIcon','--accent-color','AccentColor','--output-partial-info-plist',str(P('assets.plist').absolute()),str(res/'Assets.xcassets')],check=True)
for item in P('assetout').glob('*'): shutil.copy(item,app)
for item in res.glob('*.lproj'): shutil.copytree(item,app/item.name,dirs_exist_ok=True)
info=plistlib.loads((res/'Info.plist').read_bytes())
info.update(plistlib.loads(P('assets.plist').read_bytes()))
info.update(CFBundleDisplayName='Phone',CFBundleExecutable='Tether',CFBundleIdentifier='app.tether.s8voice',CFBundleName='Phone',CFBundleShortVersionString='1.3.8',CFBundleVersion='1030923',MinimumOSVersion='17.0',UIDeviceFamily=[1],CFBundleSupportedPlatforms=['iPhoneOS'],DTPlatformName='iphoneos',TetherCommunicationNotifications='NO')
assert '$(' not in str(info)
(app/'Info.plist').write_bytes(plistlib.dumps(info))
widget=app/'PlugIns/PhoneWidget.appex'
assert (widget/'PhoneWidget').is_file()
wi=plistlib.loads(P('../ios/PhoneWidget/Info.plist').read_bytes())
for k in ('MinimumOSVersion','CFBundleShortVersionString','CFBundleVersion','UIDeviceFamily','CFBundleSupportedPlatforms','DTPlatformName'):
 wi[k]=info[k]
wi['CFBundleIdentifier']=info['CFBundleIdentifier']+'.status'
(widget/'Info.plist').write_bytes(plistlib.dumps(wi))
P('../outputs').mkdir(exist_ok=True)
with zipfile.ZipFile('../outputs/Phone-v23-unsigned.ipa','w',8) as z:
 for p in app.rglob('*'):
  if p.is_file(): z.write(p,p.relative_to('arm'))

# Prepare a separate re-signing input with calling and messaging entitlements.
# An Apple provisioning profile granting this capability is still required on device.
import tempfile
with tempfile.TemporaryDirectory() as tmp:
 root=P(tmp)
 signed=root/'Payload/Tether.app'
 shutil.copytree(app,signed)
 for bundle,options in [(signed/'PlugIns/PhoneWidget.appex',[]),(signed,['--entitlements','../ios/Config/Calling.entitlements'])]:
  subprocess.run(['codesign','--force','--sign','-','--timestamp=none',*options,str(bundle)],check=True)
 subprocess.run(['codesign','--verify','--deep','--strict',str(signed)],check=True)
 grants=subprocess.check_output(['codesign','-d','--entitlements',':-',str(signed)])
 assert plistlib.loads(grants).get('com.apple.developer.calling-app') is True
 assert plistlib.loads(grants).get('com.apple.developer.messaging-app') is True
 with zipfile.ZipFile('../outputs/Phone-v23-resign.ipa','w',8) as z:
  for path in signed.rglob('*'):
   if path.is_file(): z.write(path,path.relative_to(root))
