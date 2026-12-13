#!/bin/sh
# Mac Analytics are not shared with Apple, nor with app developers (System
# Settings > Privacy & Security > Analytics & Improvements).
set -eu
f='/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist'
for k in AutoSubmit ThirdPartyDataSubmit; do
  [ "$(defaults read "$f" "$k" 2>/dev/null || true)" = 0 ] || defaults write "$f" "$k" -bool false
done
