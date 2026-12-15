set -e
d=../ios/TetherCore/Sources/TetherCore
for p in Playout10.swift "$d/Playout.swift"; do
 swiftc -O -module-cache-path "$PWD/xcache" "$d/Lock.swift" "$p" sim13/main.swift -o sim13/sim
 echo "$p"
 sim13/sim
done
