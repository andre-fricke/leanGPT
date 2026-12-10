#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p 'leanGPT.app/Contents/MacOS' /private/tmp/screen-chat-module-cache
xcrun swiftc -swift-version 5 -O -parse-as-library \
  -module-cache-path /private/tmp/screen-chat-module-cache -framework PDFKit \
  FileToolService.swift ScreenFiles.swift -o 'leanGPT.app/Contents/MacOS/ScreenFiles'
codesign --force --sign - 'leanGPT.app/Contents/MacOS/ScreenFiles'
xcrun swiftc -swift-version 5 -O -parse-as-library \
  -module-cache-path /private/tmp/screen-chat-module-cache \
  -framework AppKit -framework ScreenCaptureKit ChatCore.swift WebSources.swift ChatHistory.swift ChatHistoryList.swift CapturePolicy.swift ScreenCapture.swift LeanGPT.swift -o 'leanGPT.app/Contents/MacOS/leanGPT'
cp Info.plist 'leanGPT.app/Contents/Info.plist'
codesign --force --sign - 'leanGPT.app'
codesign --verify --strict 'leanGPT.app'
echo 'Built leanGPT.app'
