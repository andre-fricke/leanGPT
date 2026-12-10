#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p /private/tmp/screen-chat-module-cache
TASK_TEST_DIR=$(mktemp -d /private/tmp/screen-chat-test-bin.XXXXXX)
trap 'rmdir "$TASK_TEST_DIR" 2>/dev/null || true' EXIT
xcrun swiftc -swift-version 5 -parse-as-library \
  -module-cache-path /private/tmp/screen-chat-module-cache \
  ChatCore.swift WebSources.swift CapturePolicy.swift CoreTests.swift -o "$TASK_TEST_DIR/core-tests"
"$TASK_TEST_DIR/core-tests"
unlink "$TASK_TEST_DIR/core-tests"
