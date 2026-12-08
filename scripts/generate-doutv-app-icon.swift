#!/usr/bin/env swift

import AppKit
import Foundation

private let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
private let assets = root.appendingPathComponent(
    "DouTV/Assets.xcassets/App Icon & Top Shelf Image.brandassets"
)
private let appIcon = assets.appendingPathComponent("App Icon.imagestack")
private let storeIcon = assets.appendingPathComponent(
    "App Icon - App Store.imagestack"
)

private struct PNGSize {
    let width: Int
    let height: Int
}

private func makeBitmap(width: Int, height: Int) -> NSBitmapImageRep? {
    NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )
}

private func writePNG(
    to url: URL,
    size: PNGSize,
    draw: (NSRect) -> Void
) throws {
    guard
        let bitmap = makeBitmap(width: size.width, height: size.height),
        let context = NSGraphicsContext(bitmapImageRep: bitmap)
    else {
        throw NSError(domain: "DouTVIcon", code: 1)
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    NSGraphicsContext.current?.shouldAntialias = true

    let rect = NSRect(
        x: 0,
        y: 0,
        width: size.width,
        height: size.height
    )
    NSColor.clear.setFill()
    rect.fill()
    draw(rect)
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()

    guard let data = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "DouTVIcon", code: 2)
    }
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try data.write(to: url, options: .atomic)
}

private func loadMusicMark() throws -> NSImage {
    let sourceURL = root.appendingPathComponent(
        "docs/brand/douyin-music-note-source.png"
    )
    let outputURL = root.appendingPathComponent(
        "docs/brand/douyin-music-note.png"
    )
    guard
        let data = try? Data(contentsOf: sourceURL),
        let source = NSBitmapImageRep(data: data)
    else {
        throw NSError(domain: "DouTVIcon", code: 3)
    }

    let width = source.pixelsWide
    let height = source.pixelsHigh
    var background = [Bool](repeating: false, count: width * height)
    var queue: [Int] = []
    queue.reserveCapacity(width * height / 3)

    func isBackground(_ x: Int, _ y: Int) -> Bool {
        guard
            let color = source.colorAt(x: x, y: y)?
                .usingColorSpace(.deviceRGB)
        else {
            return false
        }
        let components = [
            color.redComponent,
            color.greenComponent,
            color.blueComponent
        ]
        return components.min()! >= 0.72
            && components.max()! - components.min()! <= 0.08
    }

    func enqueue(_ x: Int, _ y: Int) {
        guard x >= 0, y >= 0, x < width, y < height else { return }
        let index = y * width + x
        guard !background[index], isBackground(x, y) else { return }
        background[index] = true
        queue.append(index)
    }

    for x in 0..<width {
        enqueue(x, 0)
        enqueue(x, height - 1)
    }
    for y in 0..<height {
        enqueue(0, y)
        enqueue(width - 1, y)
    }

    var cursor = 0
    while cursor < queue.count {
        let index = queue[cursor]
        cursor += 1
        let x = index % width
        let y = index / width
        enqueue(x - 1, y)
        enqueue(x + 1, y)
        enqueue(x, y - 1)
        enqueue(x, y + 1)
    }

    var minX = width
    var minY = height
    var maxX = 0
    var maxY = 0
    for y in 0..<height {
        for x in 0..<width where !background[y * width + x] {
            minX = min(minX, x)
            minY = min(minY, y)
            maxX = max(maxX, x)
            maxY = max(maxY, y)
        }
    }
    guard minX <= maxX, minY <= maxY else {
        throw NSError(domain: "DouTVIcon", code: 4)
    }

    let cropWidth = maxX - minX + 1
    let cropHeight = maxY - minY + 1
    guard let output = makeBitmap(width: cropWidth, height: cropHeight) else {
        throw NSError(domain: "DouTVIcon", code: 5)
    }
    output.size = NSSize(width: cropWidth, height: cropHeight)

    for y in minY...maxY {
        for x in minX...maxX where !background[y * width + x] {
            if let color = source.colorAt(x: x, y: y) {
                output.setColor(color, atX: x - minX, y: y - minY)
            }
        }
    }
    guard let png = output.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "DouTVIcon", code: 6)
    }
    try png.write(to: outputURL, options: .atomic)

    let image = NSImage(size: NSSize(width: cropWidth, height: cropHeight))
    image.addRepresentation(output)
    return image
}

private let musicMarkImage = try loadMusicMark()

private func drawOpaqueBlack(in rect: NSRect) {
    NSColor(calibratedWhite: 0.018, alpha: 1).setFill()
    rect.fill()
}

private func drawMusicMark(in rect: NSRect) {
    let aspect = musicMarkImage.size.width / musicMarkImage.size.height
    var target = rect
    if rect.width / rect.height > aspect {
        target.size.width = rect.height * aspect
        target.origin.x = rect.midX - target.width / 2
    } else {
        target.size.height = rect.width / aspect
        target.origin.y = rect.midY - target.height / 2
    }
    musicMarkImage.draw(
        in: target,
        from: .zero,
        operation: .sourceOver,
        fraction: 1
    )
}

private func drawWordmark(
    in rect: NSRect,
    maximumWidthRatio: CGFloat = 0.46,
    maximumHeightRatio: CGFloat = 0.42
) {
    let maximumWidth = rect.width * maximumWidthRatio
    let maximumHeight = rect.height * maximumHeightRatio
    var markHeight = maximumHeight

    func measuredWidth(_ size: CGFloat) -> CGFloat {
        let tvFont = NSFont.systemFont(
            ofSize: size * 0.88,
            weight: .bold
        )
        let tvWidth = ("tv" as NSString).size(
            withAttributes: [.font: tvFont]
        ).width
        return size * 0.70 + size * 0.12 + tvWidth
    }

    var measured = measuredWidth(markHeight)
    while measured > maximumWidth, markHeight > 1 {
        markHeight *= maximumWidth / measured
        measured = measuredWidth(markHeight)
    }

    let startX = rect.midX - measured / 2
    let bottomY = rect.midY - markHeight / 2
    let markWidth = markHeight * 0.70
    drawMusicMark(
        in: NSRect(
            x: startX,
            y: bottomY,
            width: markWidth,
            height: markHeight
        )
    )

    let tvFont = NSFont.systemFont(
        ofSize: markHeight * 0.88,
        weight: .bold
    )
    let tv = NSAttributedString(
        string: "tv",
        attributes: [
            .font: tvFont,
            .foregroundColor: NSColor.white,
            .kern: -markHeight * 0.015
        ]
    )
    tv.draw(
        at: NSPoint(
            x: startX + markWidth + markHeight * 0.12,
            y: bottomY + markHeight * 0.02
        )
    )
}

private func renderBackground(to url: URL, size: PNGSize) throws {
    try writePNG(to: url, size: size) { rect in
        drawOpaqueBlack(in: rect)
    }
}

private func renderWordmarkLayer(to url: URL, size: PNGSize) throws {
    try writePNG(to: url, size: size) { rect in
        drawWordmark(in: rect)
    }
}

private func renderTopShelf(to url: URL, size: PNGSize) throws {
    try writePNG(to: url, size: size) { rect in
        drawOpaqueBlack(in: rect)
        drawWordmark(
            in: rect,
            maximumWidthRatio: 0.34,
            maximumHeightRatio: 0.30
        )
    }
}

private func renderIconStack(
    at directory: URL,
    oneX: PNGSize,
    oneXDirectory: String
) throws {
    let twoX = PNGSize(width: oneX.width * 2, height: oneX.height * 2)
    let back = directory.appendingPathComponent(
        "Back.imagestacklayer/Content.imageset"
    )
    let middle = directory.appendingPathComponent(
        "Middle.imagestacklayer/Content.imageset"
    )
    let front = directory.appendingPathComponent(
        "Front.imagestacklayer/Content.imageset"
    )

    try renderBackground(
        to: back.appendingPathComponent("Back-\(oneX.width)x\(oneX.height).png"),
        size: oneX
    )
    try renderBackground(
        to: back.appendingPathComponent(
            "Back-\(twoX.width)x\(twoX.height)@2x.png"
        ),
        size: twoX
    )

    try writePNG(
        to: middle.appendingPathComponent(
            "Middle-\(oneX.width)x\(oneX.height).png"
        ),
        size: oneX
    ) { _ in }
    try writePNG(
        to: middle.appendingPathComponent(
            "Middle-\(twoX.width)x\(twoX.height)@2x.png"
        ),
        size: twoX
    ) { _ in }

    try renderWordmarkLayer(
        to: front.appendingPathComponent(
            "Front-\(oneX.width)x\(oneX.height).png"
        ),
        size: oneX
    )
    try renderWordmarkLayer(
        to: front.appendingPathComponent(
            "Front-\(twoX.width)x\(twoX.height)@2x.png"
        ),
        size: twoX
    )
}

try renderIconStack(
    at: appIcon,
    oneX: PNGSize(width: 400, height: 240),
    oneXDirectory: "App Icon"
)
try renderIconStack(
    at: storeIcon,
    oneX: PNGSize(width: 1280, height: 768),
    oneXDirectory: "App Icon - App Store"
)

let shelf = assets.appendingPathComponent("Top Shelf Image.imageset")
try renderTopShelf(
    to: shelf.appendingPathComponent("Top Shelf Image-1920x720.png"),
    size: PNGSize(width: 1920, height: 720)
)
try renderTopShelf(
    to: shelf.appendingPathComponent("Top Shelf Image-3840x1440@2x.png"),
    size: PNGSize(width: 3840, height: 1440)
)

let wideShelf = assets.appendingPathComponent("Top Shelf Image Wide.imageset")
try renderTopShelf(
    to: wideShelf.appendingPathComponent("Top Shelf Image Wide-2320x720.png"),
    size: PNGSize(width: 2320, height: 720)
)
try renderTopShelf(
    to: wideShelf.appendingPathComponent("Top Shelf Image Wide-4640x1440@2x.png"),
    size: PNGSize(width: 4640, height: 1440)
)

try writePNG(
    to: root.appendingPathComponent("docs/brand/app-icon.png"),
    size: PNGSize(width: 800, height: 480)
) { rect in
    drawOpaqueBlack(in: rect)
    drawWordmark(in: rect)
}
