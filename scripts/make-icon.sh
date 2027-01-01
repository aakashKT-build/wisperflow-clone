#!/bin/bash
# Regenerates native/Gossip.icns after design/logo.svg changes.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/gossip-icon.XXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT
mkdir "$scratch/Gossip.iconset"
cat > "$scratch/render.swift" <<'SWIFT'
import AppKit
let logo = NSImage(contentsOfFile: CommandLine.arguments[1])!
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let size = points * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        logo.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
        NSGraphicsContext.current!.flushGraphics()
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try bitmap.representation(using: .png, properties: [:])!
            .write(to: URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent(name))
    }
}
SWIFT
xcrun swift "$scratch/render.swift" design/logo.svg "$scratch/Gossip.iconset"
iconutil -c icns "$scratch/Gossip.iconset" -o native/Gossip.icns
