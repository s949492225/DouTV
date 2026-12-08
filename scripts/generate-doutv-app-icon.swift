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

private func writePNG(
    to url: URL,
    size: PNGSize,
    draw: (NSRect) -> Void
) throws {
    guard
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: size.width,
            pixelsHigh: size.height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ),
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

private func drawOpaqueBlack(in rect: NSRect) {
    NSColor(calibratedWhite: 0.018, alpha: 1).setFill()
    rect.fill()
}

private func drawMusicMark(in rect: NSRect) {
    NSColor.white.setFill()
    NSColor.white.setStroke()

    let head = NSBezierPath(
        ovalIn: NSRect(
            x: rect.minX + rect.width * 0.02,
            y: rect.minY + rect.height * 0.02,
            width: rect.width * 0.50,
            height: rect.height * 0.27
        )
    )
    let transform = NSAffineTransform()
    transform.translateX(
        by: head.bounds.midX,
        yBy: head.bounds.midY
    )
    transform.rotate(byDegrees: -18)
    transform.translateX(
        by: -head.bounds.midX,
        yBy: -head.bounds.midY
    )
    head.transform(using: transform as AffineTransform)
    head.fill()

    let stem = NSBezierPath()
    stem.lineWidth = rect.width * 0.17
    stem.lineCapStyle = .round
    stem.move(
        to: NSPoint(
            x: rect.minX + rect.width * 0.55,
            y: rect.minY + rect.height * 0.13
        )
    )
    stem.curve(
        to: NSPoint(
            x: rect.minX + rect.width * 0.54,
            y: rect.minY + rect.height * 0.92
        ),
        controlPoint1: NSPoint(
            x: rect.minX + rect.width * 0.56,
            y: rect.minY + rect.height * 0.46
        ),
        controlPoint2: NSPoint(
            x: rect.minX + rect.width * 0.46,
            y: rect.minY + rect.height * 0.76
        )
    )
    stem.stroke()

    let flag = NSBezierPath()
    flag.lineWidth = rect.width * 0.16
    flag.lineCapStyle = .round
    flag.move(
        to: NSPoint(
            x: rect.minX + rect.width * 0.55,
            y: rect.minY + rect.height * 0.88
        )
    )
    flag.curve(
        to: NSPoint(
            x: rect.minX + rect.width * 0.96,
            y: rect.minY + rect.height * 0.58
        ),
        controlPoint1: NSPoint(
            x: rect.minX + rect.width * 0.84,
            y: rect.minY + rect.height * 0.94
        ),
        controlPoint2: NSPoint(
            x: rect.minX + rect.width * 0.98,
            y: rect.minY + rect.height * 0.76
        )
    )
    flag.stroke()

    let echo = NSBezierPath()
    echo.lineWidth = rect.width * 0.10
    echo.lineCapStyle = .round
    echo.move(
        to: NSPoint(
            x: rect.minX + rect.width * 0.58,
            y: rect.minY + rect.height * 0.70
        )
    )
    echo.curve(
        to: NSPoint(
            x: rect.minX + rect.width * 0.82,
            y: rect.minY + rect.height * 0.54
        ),
        controlPoint1: NSPoint(
            x: rect.minX + rect.width * 0.75,
            y: rect.minY + rect.height * 0.70
        ),
        controlPoint2: NSPoint(
            x: rect.minX + rect.width * 0.83,
            y: rect.minY + rect.height * 0.61
        )
    )
    echo.stroke()
}

private func drawWordmark(
    in rect: NSRect,
    maximumWidthRatio: CGFloat = 0.36,
    maximumHeightRatio: CGFloat = 0.18
) {
    let maximumWidth = rect.width * maximumWidthRatio
    let maximumHeight = rect.height * maximumHeightRatio
    var markHeight = maximumHeight

    func measuredWidth(_ size: CGFloat) -> CGFloat {
        let tvFont = NSFont.systemFont(
            ofSize: size * 0.56,
            weight: .semibold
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
        ofSize: markHeight * 0.56,
        weight: .semibold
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
            y: bottomY + markHeight * 0.08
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
            maximumWidthRatio: 0.28,
            maximumHeightRatio: 0.14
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
