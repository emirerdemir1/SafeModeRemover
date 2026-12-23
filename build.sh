#!/bin/zsh
# Build SafeModeRemover CLI binary (arm64, iOS 12) and sign it.
set -e
cd "$(dirname "$0")"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
mkdir -p build
xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=12.0 -isysroot "$SDK" \
  -fobjc-arc -framework Foundation -o build/safemoderemover cli/main.m
"$HOME/theos/bin/ldid" -S build/safemoderemover
ls -lh build/safemoderemover
