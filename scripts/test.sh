#!/usr/bin/env bash
# Runs the tests. Extra arguments go to `swift test`, such as --filter EngineSwitcherTests.
# SwiftPM does not always pass the Command Line Tools' macro folder on to the compiler. Without it, compiling
# fails at random with "plugin for module 'TestingMacros' not found".
set -euo pipefail
cd "$(dirname "$0")/.."
PLUGINS="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
FLAGS=()
[ -d "$PLUGINS" ] && FLAGS=(-Xswiftc -plugin-path -Xswiftc "$PLUGINS")
exec swift test ${FLAGS[@]+"${FLAGS[@]}"} "$@"
