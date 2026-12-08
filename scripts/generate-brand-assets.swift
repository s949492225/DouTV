#!/usr/bin/env swift

// Legacy pre-v0.2.13 TV artwork generator. Use generate-doutv-app-icon.swift
// for the current Douyin-note + tv layered app icon.

import AppKit
import CoreGraphics
import Foundation

private struct Variant {
    let width: Int
    let height: Int
    let scale: Int
}

private let iconVariants = [
    Variant(width: 400, height: 240, scale: 1),
    Variant(width: 800, height: 480, scale: 2)
]

private let appStoreIconVariants = [
    Variant(width: 1_280, height: 768, scale: 1),
    Variant(width: 2_560, height: 1_536, scale: 2)
]

private let topShelfVariants = [
    Variant(width: 1_920, height: 720, scale: 1),
    Variant(width: 3_840, height: 1_440, scale: 2)
]

private let topShelfWideVariants = [
    Variant(width: 2_320, height: 720, scale: 1),
    Variant(width: 4_640, height: 1_440, scale: 2)
]

private enum Layer: String {
    case back = "Back"
    case middle = "Middle"
    case front = "Front"
}

private let projectRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
private let assetsRoot = projectRoot
    .appendingPathComponent("DouTV/Assets.xcassets", isDirectory: true)
private let brandRoot = assetsRoot
    .appendingPathComponent("App Icon & Top Shelf Image.brandassets", isDirectory: true)

private let fileManager = FileManager.default

private func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        colorSpace: CGColorSpaceCreateDeviceRGB(),
        components: [red, green, blue, alpha]
    )!
}

private func makeContext(width: Int, height: Int) -> CGContext {
    let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.setAllowsAntialiasing(true)
    context.setShouldAntialias(true)
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    return context
}

private func fillLinearGradient(
    _ context: CGContext,
    size: CGSize,
    colors: [CGColor],
    locations: [CGFloat],
    start: CGPoint,
    end: CGPoint
) {
    let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: colors as CFArray,
        locations: locations
    )!
    context.saveGState()
    context.drawLinearGradient(gradient, start: start, end: end, options: [])
    context.restoreGState()
}

private func fillRadialGradient(
    _ context: CGContext,
    center: CGPoint,
    radius: CGFloat,
    colors: [CGColor],
    locations: [CGFloat]
) {
    let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: colors as CFArray,
        locations: locations
    )!
    context.saveGState()
    context.drawRadialGradient(
        gradient,
        startCenter: center,
        startRadius: 0,
        endCenter: center,
        endRadius: radius,
        options: []
    )
    context.restoreGState()
}

private func drawBack(in context: CGContext, size: CGSize) {
    let width = size.width
    let height = size.height
    fillLinearGradient(
        context,
        size: size,
        colors: [
            rgb(0.020, 0.024, 0.034),
            rgb(0.055, 0.048, 0.060),
            rgb(0.010, 0.012, 0.017)
        ],
        locations: [0, 0.52, 1],
        start: CGPoint(x: 0, y: 0),
        end: CGPoint(x: width, y: height)
    )

    fillRadialGradient(
        context,
        center: CGPoint(x: width * 0.18, y: height * 0.22),
        radius: width * 0.40,
        colors: [
            rgb(0.06, 0.72, 0.80, 0.10),
            rgb(0.04, 0.46, 0.62, 0.035),
            rgb(0.02, 0.03, 0.08, 0)
        ],
        locations: [0, 0.46, 1]
    )
    fillRadialGradient(
        context,
        center: CGPoint(x: width * 0.84, y: height * 0.72),
        radius: width * 0.38,
        colors: [
            rgb(1.0, 0.17, 0.48, 0.12),
            rgb(0.55, 0.09, 0.35, 0.035),
            rgb(0.02, 0.03, 0.08, 0)
        ],
        locations: [0, 0.45, 1]
    )

    let vignette = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [
            rgb(0, 0, 0, 0),
            rgb(0, 0, 0, 0.54)
        ] as CFArray,
        locations: [0.48, 1]
    )!
    context.saveGState()
    context.drawRadialGradient(
        vignette,
        startCenter: CGPoint(x: width * 0.5, y: height * 0.48),
        startRadius: min(width, height) * 0.22,
        endCenter: CGPoint(x: width * 0.5, y: height * 0.5),
        endRadius: max(width, height) * 0.72,
        options: []
    )
    context.restoreGState()
}

private func drawMiddle(in context: CGContext, size: CGSize) {
    let width = size.width
    let height = size.height
    fillRadialGradient(
        context,
        center: CGPoint(x: width * 0.36, y: height * 0.43),
        radius: width * 0.30,
        colors: [
            rgb(0.18, 0.95, 1.0, 0.08),
            rgb(0.18, 0.78, 1.0, 0.02),
            rgb(0, 0, 0, 0)
        ],
        locations: [0, 0.52, 1]
    )
    fillRadialGradient(
        context,
        center: CGPoint(x: width * 0.67, y: height * 0.56),
        radius: width * 0.26,
        colors: [
            rgb(1.0, 0.22, 0.58, 0.10),
            rgb(1.0, 0.12, 0.42, 0.025),
            rgb(0, 0, 0, 0)
        ],
        locations: [0, 0.48, 1]
    )
}

private func drawFront(in context: CGContext, size: CGSize) {
    let designWidth: CGFloat = 400
    let designHeight: CGFloat = 240
    let scale = min(size.width / designWidth, size.height / designHeight)
    let offset = CGPoint(
        x: (size.width - designWidth * scale) / 2,
        y: (size.height - designHeight * scale) / 2
    )
    context.saveGState()
    context.translateBy(x: offset.x, y: offset.y)
    context.scaleBy(x: scale, y: scale)

    let television = CGRect(x: 69, y: 48, width: 262, height: 139)
    let screen = CGRect(x: 85, y: 64, width: 230, height: 107)
    let shortVideo = CGRect(x: 173, y: 72, width: 54, height: 91)
    let neck = CGRect(x: 185, y: 186, width: 30, height: 13)
    let base = CGRect(x: 151, y: 197, width: 98, height: 11)

    context.setShadow(
        offset: CGSize(width: 0, height: 10),
        blur: 20,
        color: rgb(0, 0, 0, 0.40)
    )
    context.setFillColor(rgb(0.985, 0.975, 1.0))
    context.addPath(
        CGPath(
            roundedRect: television,
            cornerWidth: 30,
            cornerHeight: 30,
            transform: nil
        )
    )
    context.fillPath()

    context.addPath(
        CGPath(
            roundedRect: neck,
            cornerWidth: 5,
            cornerHeight: 5,
            transform: nil
        )
    )
    context.fillPath()
    context.addPath(
        CGPath(
            roundedRect: base,
            cornerWidth: 5,
            cornerHeight: 5,
            transform: nil
        )
    )
    context.fillPath()
    context.setShadow(offset: .zero, blur: 0, color: nil)

    context.setBlendMode(.clear)
    context.addPath(
        CGPath(
            roundedRect: screen,
            cornerWidth: 18,
            cornerHeight: 18,
            transform: nil
        )
    )
    context.fillPath()
    context.setBlendMode(.normal)

    context.setFillColor(rgb(1.0, 0.19, 0.52))
    context.addPath(
        CGPath(
            roundedRect: shortVideo,
            cornerWidth: 17,
            cornerHeight: 17,
            transform: nil
        )
    )
    context.fillPath()

    context.setFillColor(rgb(1.0, 1.0, 1.0))
    context.beginPath()
    context.move(to: CGPoint(x: 190, y: 99))
    context.addLine(to: CGPoint(x: 217, y: 117.5))
    context.addLine(to: CGPoint(x: 190, y: 136))
    context.closePath()
    context.fillPath()

    context.restoreGState()
}

private func drawUprightImage(
    _ image: CGImage,
    in rect: CGRect,
    context: CGContext
) {
    context.saveGState()
    context.translateBy(x: rect.minX, y: rect.maxY)
    context.scaleBy(x: 1, y: -1)
    context.draw(
        image,
        in: CGRect(origin: .zero, size: rect.size)
    )
    context.restoreGState()
}

private func renderLayer(_ layer: Layer, variant: Variant) -> CGImage {
    let size = CGSize(width: variant.width, height: variant.height)
    let context = makeContext(width: variant.width, height: variant.height)
    switch layer {
    case .back:
        drawBack(in: context, size: size)
    case .middle:
        drawMiddle(in: context, size: size)
    case .front:
        drawFront(in: context, size: size)
    }
    return context.makeImage()!
}

private func renderComposite(variant: Variant) -> CGImage {
    let context = makeContext(width: variant.width, height: variant.height)
    let size = CGSize(width: variant.width, height: variant.height)
    drawBack(in: context, size: size)
    drawMiddle(in: context, size: size)
    drawUprightImage(
        renderLayer(.front, variant: variant),
        in: CGRect(origin: .zero, size: size),
        context: context
    )
    return context.makeImage()!
}

private func renderTopShelf(variant: Variant) -> CGImage {
    let context = makeContext(width: variant.width, height: variant.height)
    let size = CGSize(width: variant.width, height: variant.height)
    drawBack(in: context, size: size)
    drawMiddle(in: context, size: size)

    let iconHeight = CGFloat(variant.height) * 0.68
    let iconWidth = iconHeight * 5 / 3
    let standardWideWidth = CGFloat(variant.height) * 1920 / 720
    let safeHorizontalInset = max(0, (CGFloat(variant.width) - standardWideWidth) / 2)
    let iconRect = CGRect(
        x: safeHorizontalInset + CGFloat(variant.height) * 0.08,
        y: (CGFloat(variant.height) - iconHeight) / 2,
        width: iconWidth,
        height: iconHeight
    )
    drawUprightImage(
        renderLayer(
            .front,
            variant: Variant(
                width: Int(iconRect.width),
                height: Int(iconRect.height),
                scale: 1
            )
        ),
        in: iconRect,
        context: context
    )

    let titleSize = CGFloat(variant.height) * 0.20
    let subtitleSize = CGFloat(variant.height) * 0.055
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineSpacing = CGFloat(variant.height) * 0.02
    let title = NSAttributedString(
        string: "DouTV",
        attributes: [
            .font: NSFont.systemFont(ofSize: titleSize, weight: .bold),
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraph
        ]
    )
    let subtitle = NSAttributedString(
        string: "BIG SCREEN SHORT VIDEO",
        attributes: [
            .font: NSFont.systemFont(ofSize: subtitleSize, weight: .semibold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.64),
            .kern: subtitleSize * 0.07
        ]
    )
    let textX = iconRect.maxX + CGFloat(variant.width) * 0.045
    let titleY = CGFloat(variant.height) * 0.39
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    title.draw(at: NSPoint(x: textX, y: titleY))
    subtitle.draw(
        at: NSPoint(
            x: textX,
            y: CGFloat(variant.height) * 0.62
        )
    )
    NSGraphicsContext.restoreGraphicsState()
    return context.makeImage()!
}

private func writePNG(_ image: CGImage, to url: URL) throws {
    try fileManager.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    let representation = NSBitmapImageRep(cgImage: image)
    representation.size = NSSize(width: image.width, height: image.height)
    let data = representation.representation(using: .png, properties: [:])!
    try data.write(to: url, options: .atomic)
}

private func writeJSON(_ object: Any, to url: URL) throws {
    try fileManager.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    let data = try JSONSerialization.data(
        withJSONObject: object,
        options: [.prettyPrinted, .sortedKeys]
    )
    try data.write(to: url, options: .atomic)
}

private func writeImagesetContents(
    to directory: URL,
    images: [[String: String]]
) throws {
    try writeJSON(
        [
            "images": images,
            "info": ["author": "xcode", "version": 1]
        ],
        to: directory.appendingPathComponent("Contents.json")
    )
}

private func generateIconStack(named stackName: String, variants: [Variant]) throws {
    let stackRoot = brandRoot.appendingPathComponent("\(stackName).imagestack", isDirectory: true)
    try writeJSON(
        [
            "info": ["author": "xcode", "version": 1],
            "layers": [
                ["filename": "Front.imagestacklayer"],
                ["filename": "Middle.imagestacklayer"],
                ["filename": "Back.imagestacklayer"]
            ]
        ],
        to: stackRoot.appendingPathComponent("Contents.json")
    )

    for layer in [Layer.front, .middle, .back] {
        let layerRoot = stackRoot.appendingPathComponent(
            "\(layer.rawValue).imagestacklayer",
            isDirectory: true
        )
        let contentRoot = layerRoot.appendingPathComponent("Content.imageset", isDirectory: true)
        try writeJSON(
            ["info": ["author": "xcode", "version": 1]],
            to: layerRoot.appendingPathComponent("Contents.json")
        )
        var imageEntries: [[String: String]] = []
        for variant in variants {
            let suffix = variant.scale == 1 ? "" : "@\(variant.scale)x"
            let filename = "\(layer.rawValue)-\(variant.width)x\(variant.height)\(suffix).png"
            try writePNG(
                renderLayer(layer, variant: variant),
                to: contentRoot.appendingPathComponent(filename)
            )
            imageEntries.append([
                "filename": filename,
                "idiom": "tv",
                "scale": "\(variant.scale)x"
            ])
        }
        try writeImagesetContents(to: contentRoot, images: imageEntries)
    }
}

private func generateTopShelf(named name: String, variants: [Variant]) throws {
    let directory = brandRoot.appendingPathComponent("\(name).imageset", isDirectory: true)
    var entries: [[String: String]] = []
    for variant in variants {
        let suffix = variant.scale == 1 ? "" : "@\(variant.scale)x"
        let filename = "\(name)-\(variant.width)x\(variant.height)\(suffix).png"
        try writePNG(
            renderTopShelf(variant: variant),
            to: directory.appendingPathComponent(filename)
        )
        entries.append([
            "filename": filename,
            "idiom": "tv",
            "scale": "\(variant.scale)x"
        ])
    }
    try writeImagesetContents(to: directory, images: entries)
}

try fileManager.createDirectory(
    at: assetsRoot,
    withIntermediateDirectories: true
)
try writeJSON(
    ["info": ["author": "xcode", "version": 1]],
    to: assetsRoot.appendingPathComponent("Contents.json")
)

try writeJSON(
    [
        "assets": [
            [
                "filename": "App Icon - App Store.imagestack",
                "idiom": "tv",
                "role": "primary-app-icon",
                "size": "1280x768"
            ],
            [
                "filename": "App Icon.imagestack",
                "idiom": "tv",
                "role": "primary-app-icon",
                "size": "400x240"
            ],
            [
                "filename": "Top Shelf Image Wide.imageset",
                "idiom": "tv",
                "role": "top-shelf-image-wide",
                "size": "2320x720"
            ],
            [
                "filename": "Top Shelf Image.imageset",
                "idiom": "tv",
                "role": "top-shelf-image",
                "size": "1920x720"
            ]
        ],
        "info": ["author": "xcode", "version": 1]
    ],
    to: brandRoot.appendingPathComponent("Contents.json")
)

try generateIconStack(
    named: "App Icon - App Store",
    variants: appStoreIconVariants
)
try generateIconStack(
    named: "App Icon",
    variants: iconVariants
)
try generateTopShelf(named: "Top Shelf Image", variants: topShelfVariants)
try generateTopShelf(named: "Top Shelf Image Wide", variants: topShelfWideVariants)

let docsBrand = projectRoot.appendingPathComponent("docs/brand", isDirectory: true)
try writePNG(
    renderComposite(variant: Variant(width: 800, height: 480, scale: 2)),
    to: docsBrand.appendingPathComponent("app-icon.png")
)

print("Generated tvOS brand assets under \(brandRoot.path)")
