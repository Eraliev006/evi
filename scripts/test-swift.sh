#!/bin/bash
set -euo pipefail
repo_root="$(cd "$(dirname "$0")/.." && pwd)"
test_root="$(mktemp -d "${TMPDIR:-/tmp}/evi-swift-tests.XXXXXX")"
trap 'rm -rf "$test_root"' EXIT
mkdir -p "$test_root/Evi" "$test_root/EviTests"
while IFS= read -r source; do
    cp "$source" "$test_root/Evi/$(basename "$source")"
done < <(find "$repo_root/apps/ios/Evi" -name '*.swift' -type f)
cp "$repo_root"/apps/ios/EviTests/*.swift "$test_root/EviTests/"
# The application entry point is not needed in the temporary test library.
sed -i '' '/^@main$/d' "$test_root/Evi/EviApp.swift"
cat > "$test_root/Package.swift" <<'SWIFT'
// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "EviVerification",
    platforms: [.macOS("26.6")],
    targets: [
        .target(name: "Evi", path: "Evi", swiftSettings: [.defaultIsolation(MainActor.self), .unsafeFlags(["-D", "DEBUG", "-enable-bare-slash-regex"])]),
        .testTarget(name: "EviTests", dependencies: ["Evi"], path: "EviTests", swiftSettings: [.defaultIsolation(MainActor.self)])
    ],
    swiftLanguageModes: [.v5]
)
SWIFT
swift test --package-path "$test_root"
