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
info.update(CFBundleDisplayName='Tether S8',CFBundleExecutable='Tether',CFBundleIdentifier='app.tether.s8voice',CFBundleName='Tether',CFBundleShortVersionString='1.3.8',CFBundleVersion='1030912',MinimumOSVersion='17.0',UIDeviceFamily=[1],CFBundleSupportedPlatforms=['iPhoneOS'],DTPlatformName='iphoneos',TetherCommunicationNotifications='NO')
assert '$(' not in str(info)
(app/'Info.plist').write_bytes(plistlib.dumps(info))
P('../outputs').mkdir(exist_ok=True)
with zipfile.ZipFile('../outputs/Tether-S8-v13-unsigned.ipa','w',8) as z:
 for p in app.rglob('*'):
  if p.is_file(): z.write(p,p.relative_to('arm'))
