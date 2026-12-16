set -eu
mkdir -p classes guest
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
export PATH="$JAVA_HOME/bin:/opt/homebrew/share/android-commandlinetools/build-tools/36.0.0:$PATH"
sdk=/opt/homebrew/share/android-commandlinetools/platforms/android-36/android.jar
javac --release 11 -classpath "$sdk" -d classes Check.java
d8 --min-api 33 --lib "$sdk" --output guest classes/app/tether/blechecklocal/*.class
aapt2 link -I "$sdk" --manifest AndroidManifest.xml -o guest/check.zip
(cd guest && zip -q check.zip classes.dex)
zipalign -f 4 guest/check.zip guest/align.apk
if ! test -f local.jks; then keytool -genkeypair -keystore local.jks -alias local -storepass android -keypass android -keyalg RSA -validity 2 -dname CN=BLECheck; fi
apksigner sign --ks local.jks --ks-pass pass:android --out guest/check.apk guest/align.apk
swiftc main.swift -o host
mkdir -p BLECheck.app/Contents/MacOS
cp host BLECheck.app/Contents/MacOS/BLECheck
cp Info.plist BLECheck.app/Contents/
codesign -s - --force BLECheck.app
