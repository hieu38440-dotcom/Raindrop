#!/bin/sh
set -e
mkdir -p build
xcrun -sdk iphoneos clang++ -arch arm64 -miphoneos-version-min=14.0 \
  -dynamiclib -fobjc-arc -std=c++17 -O2 \
  -install_name @rpath/RainDrops.dylib \
  -framework Foundation -framework UIKit -framework Metal -framework QuartzCore \
  src/RainDrops.mm -o build/RainDrops.dylib
codesign -f -s - build/RainDrops.dylib
