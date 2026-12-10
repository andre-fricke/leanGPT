#!/bin/zsh
set -eu
cd "${0:A:h}"
TASK_TEST_DIR=$(mktemp -d /private/tmp/screen-chat-history-test-bin.XXXXXX)
trap 'rmdir "$TASK_TEST_DIR" 2>/dev/null || true' EXIT
xcrun swiftc -swift-version 5 -parse-as-library \
  -module-cache-path /private/tmp/screen-chat-module-cache \
  ChatCore.swift WebSources.swift ChatHistory.swift HistoryTests.swift -o "$TASK_TEST_DIR/history-tests"
"$TASK_TEST_DIR/history-tests"
unlink "$TASK_TEST_DIR/history-tests"
