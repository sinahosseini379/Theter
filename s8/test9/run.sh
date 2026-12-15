set -e
cd "$(dirname "$0")/.."
d=../ios/TetherCore/Sources/TetherCore
sed 's/return bytes\[0\] == 10/return host == "127.0.0.1" || bytes[0] == 10/' "$d/Util.swift" >test9/Util.swift
cpth=../android/app/build/tmp/kotlin-classes/release:../android/core/build/libs/core-1.3.8.jar:$(find "${GRADLE_USER_HOME:-$HOME/.gradle}" -name kotlin-stdlib-2.2.21.jar|head -1)
javac -cp "$cpth" test9/Phone.java
sed 's/guard a\[0\] == 10/guard offer.ip == "127.0.0.1" || a[0] == 10/' "$d/LanVoice.swift" >test9/LanVoice.swift
swiftc -D V9_TEST -module-cache-path "$PWD/xcache" -swift-version 5 $(find "$d" -name '*.swift' ! -name LibOpus.swift ! -name Util.swift ! -name LanVoice.swift) test9/LanVoice.swift test9/{Util,main}.swift -o test9/client
java -cp "test9:$cpth" Phone &
pid=$!
sleep 1
test9/client
wait $pid
