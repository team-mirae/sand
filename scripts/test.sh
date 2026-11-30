#!/bin/sh
# Runs the test suite. With only the Command Line Tools installed, the Swift
# Testing macro plugin sits outside the default search path, so add it.
set -e
PLUGINS="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
if [ -d "$PLUGINS" ]; then
  exec swift test -Xswiftc -plugin-path -Xswiftc "$PLUGINS" "$@"
fi
exec swift test "$@"
