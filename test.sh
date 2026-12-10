#!/bin/sh
set -e
cd "$(dirname "$0")"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
swiftc Sources/Converter.swift Tests/main.swift -o "$TMP/tests"
"$TMP/tests" "$TMP"
