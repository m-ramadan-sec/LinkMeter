#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .work
swiftc -D MENU_CHECKS -swift-version 5 -target "$(uname -m)-apple-macos13.0" \
  -parse-as-library Sources/LinkMeterCore/*.swift Sources/LinkMeter/*.swift \
  Scripts/MenuChecks.swift -o .work/LinkMeterPanelChecks
.work/LinkMeterPanelChecks
