set -eu
cd "$(dirname "$0")"
export HOME="$PWD/xhome" CFFIXED_USER_HOME="$PWD/xhome" CLANG_MODULE_CACHE_PATH="$PWD/xcache"
export SDKROOT=$(xcrun --sdk iphoneos --show-sdk-path)
out=$PWD/arm
mkdir -p "$out/obj" "$out/Payload/Tether.app"
app=$out/Payload/Tether.app
core=$PWD/../ios/TetherCore/Sources
c=$core/COpus
if [ ! -f "$out/opus.a" ]; then
(cd "$c"; find . -name '*.c' |xargs -P 6 -n1 sh -c 'clang -target arm64-apple-ios17.0 -O2 -w -DHAVE_CONFIG_H -Iinclude -Iconfig -Icelt -Isilk -Isilk/float -Isrc -c "$1" -o "$0/obj/o$(echo "$1"|tr / _).o"' "$out")
ar rcs "$out/opus.a" "$out"/obj/*.o
fi
echo "module COpus { umbrella \"$c/include\" export * }" > "$out/module.modulemap"
opts=(-file-prefix-map "$PWD"=/src/s8 -sdk "$SDKROOT" -target arm64-apple-ios17.0 -module-cache-path "$PWD/xcache" -I "$out" -swift-version 5 -O -whole-module-optimization)
swiftc "${opts[@]}" -module-name TetherCore -emit-module -emit-module-path "$out/TetherCore.swiftmodule" -emit-library -static -o "$out/libTetherCore.a" $(find "$core/TetherCore" -name '*.swift')
mkdir -p "$out/SourceTmp"; cp -R ../ios/Tether/ "$out/SourceTmp"
find "$out/SourceTmp" -name '*.swift' -exec sed -i '' -e 's/import Perception/import Observation/g;s/@Perceptible/@Observable/g;s/@PerceptionIgnored/@ObservationIgnored/g;s/@Perception.Bindable/@Bindable/g;s/WithPerceptionTracking {/Group {/g' {} +
python3 native.py
widget="$app/PlugIns/PhoneWidget.appex"
mkdir -p "$widget"
swiftc "${opts[@]}" -parse-as-library -application-extension -D PHONE_WIDGET -module-name PhoneWidget \
  ../ios/Tether/App/PhoneActivity.swift ../ios/PhoneWidget/PhoneWidget.swift -o "$widget/PhoneWidget"
swiftc "${opts[@]}" -Onone -module-name Tether -L "$out" -lTetherCore "$out/opus.a" $(find arm/SourceTmp -name '*.swift') -o "$app/Tether"
