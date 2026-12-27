#!/bin/bash
# Uses the newest Xcode 26 on this Mac.
XC=$(ls -d /Applications/Xcode_26*.app | sort -V | tail -1)
echo "Using $XC"
sudo xcode-select -s "$XC"
xcodebuild -version
