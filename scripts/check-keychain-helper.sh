#!/usr/bin/env bash
# Proves that the Keychain helper keeps its access after an update of the app, with a made-up key:
# two different programs signed as Teams Recorder use the same helper, and a stranger is refused.
set -euo pipefail
cd "$(dirname "$0")/.."
HELPER="$PWD/Resources/TeamsRecorderKeychain"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cat > "$WORK/base.swift" <<'SWIFT'
import Foundation
// Calls the helper as the app does. Arguments: helper, action, input. Prints "<exit code>:<output>".
let process = Process(), input = Pipe(), output = Pipe()
process.executableURL = URL(fileURLWithPath: CommandLine.arguments[1])
process.arguments = [CommandLine.arguments[2], "check-demo"]
process.standardInput = input
process.standardOutput = output
try! process.run()
input.fileHandleForWriting.write(Data(CommandLine.arguments[3].utf8))
input.fileHandleForWriting.closeFile()
let data = output.fileHandleForReading.readDataToEndOfFile()
process.waitUntilExit()
print("\(process.terminationStatus):\(String(decoding: data, as: UTF8.self))")
let version = "VERSION"
SWIFT
for v in old new; do
    mkdir "$WORK/$v"
    sed "s/VERSION/$v/" "$WORK/base.swift" > "$WORK/$v/main.swift"
    swiftc "$WORK/$v/main.swift" -o "$WORK/$v/app" &
done
wait
for v in old new; do
    codesign --force --identifier nl.sourcelabs.teamsrecorder --sign "Teams Recorder Local Signing" "$WORK/$v/app" 2>/dev/null
done
expect() {
    local wanted="$1" name="$2"; shift 2
    local got; got=$("$@")
    [[ "$got" == "$wanted" ]] || { echo "Keychain helper check failed: $name (got '$got')" >&2; exit 1; }
}
cp "$WORK/old/app" "$WORK/stranger"
codesign --force --identifier nl.example.stranger --sign - "$WORK/stranger" 2>/dev/null
expect "0:" "the old version saves a key" "$WORK/old/app" "$HELPER" write demo-1
# After an update the helper is a new file with the same contents.
cp "$HELPER" "$WORK/helper"
expect "0:demo-1" "the new version reads it" "$WORK/new/app" "$WORK/helper" read ""
expect "0:" "the new version changes it" "$WORK/new/app" "$WORK/helper" write demo-2
expect "0:demo-2" "the change is saved" "$WORK/new/app" "$WORK/helper" read ""
expect "3:" "a stranger is refused" "$WORK/stranger" "$WORK/helper" read ""
expect "0:" "the new version deletes it" "$WORK/new/app" "$WORK/helper" write ""
expect "1:" "it is gone" "$WORK/new/app" "$WORK/helper" read ""
security delete-generic-password -s nl.sourcelabs.teamsrecorder.keys -a check-demo >/dev/null 2>&1 || true
echo "Keychain helper check passed"
