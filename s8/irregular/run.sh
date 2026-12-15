set -e
d=../ios/TetherCore/Sources/TetherCore
for p in Playout10.swift "$d/Playout.swift"; do
 swiftc -O -module-cache-path "$PWD/xcache" "$d/Lock.swift" "$p" irregular/main.swift -o irregular/sim
 echo "$p"
 irregular/sim
done
