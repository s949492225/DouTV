#!/usr/bin/env swift

import AppKit
import Foundation

private let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
private let bundle = root.appendingPathComponent(
    "DouTV/Assets.xcassets/App Icon & Top Shelf Image.brandassets"
)

private func fail(_ message: String) -> Never {
    fputs("ICON_TEST_FAIL \(message)\n", stderr)
    exit(1)
}

private func bitmap(_ relativePath: String) -> NSBitmapImageRep {
    let url = bundle.appendingPathComponent(relativePath)
    guard
        let data = try? Data(contentsOf: url),
        let image = NSBitmapImageRep(data: data)
    else {
        fail("missing \(relativePath)")
    }
    return image
}

private func verifyNoStaticLayerEffects() {
    for stackName in ["App Icon.imagestack", "App Icon - App Store.imagestack"] {
        let stackURL = bundle.appendingPathComponent(stackName)
        let contentsURL = stackURL.appendingPathComponent("Contents.json")
        guard
            let data = try? Data(contentsOf: contentsURL),
            let object = try? JSONSerialization.jsonObject(with: data)
                as? [String: Any],
            let layers = object["layers"] as? [[String: Any]]
        else {
            fail("invalid \(stackName) layer manifest")
        }
        guard layers.count == 2 else {
            fail("\(stackName) must use exactly back+front layers")
        }
        guard !FileManager.default.fileExists(
            atPath: stackURL
                .appendingPathComponent("Middle.imagestacklayer")
                .path
        ) else {
            fail("\(stackName) retains an empty middle layer")
        }
    }
}

private func alphaBoundingBox(_ image: NSBitmapImageRep) -> NSRect {
    var minX = image.pixelsWide
    var minY = image.pixelsHigh
    var maxX = -1
    var maxY = -1
    for y in 0..<image.pixelsHigh {
        for x in 0..<image.pixelsWide {
            guard
                let color = image.colorAt(x: x, y: y)?
                    .usingColorSpace(.deviceRGB),
                color.alphaComponent > 0.1
            else {
                continue
            }
            minX = min(minX, x)
            minY = min(minY, y)
            maxX = max(maxX, x)
            maxY = max(maxY, y)
        }
    }
    guard maxX >= minX, maxY >= minY else {
        fail("empty alpha artwork")
    }
    return NSRect(
        x: minX,
        y: minY,
        width: maxX - minX + 1,
        height: maxY - minY + 1
    )
}

private func verifyTransparentFront(
    _ relativePath: String,
    width: Int,
    height: Int
) {
    let image = bitmap(relativePath)
    guard image.pixelsWide == width, image.pixelsHigh == height else {
        fail("unexpected front size \(relativePath)")
    }
    for point in [
        (0, 0),
        (width - 1, 0),
        (0, height - 1),
        (width - 1, height - 1)
    ] {
        let alpha = image.colorAt(x: point.0, y: point.1)?
            .usingColorSpace(.deviceRGB)?
            .alphaComponent ?? 1
        guard alpha < 0.02 else {
            fail("front layer has an opaque corner \(relativePath)")
        }
    }
    let box = alphaBoundingBox(image)
    let widthRatio = box.width / CGFloat(width)
    let heightRatio = box.height / CGFloat(height)
    guard (0.32...0.60).contains(widthRatio) else {
        fail("wordmark width ratio \(widthRatio) in \(relativePath)")
    }
    guard (0.24...0.50).contains(heightRatio) else {
        fail("wordmark height ratio \(heightRatio) in \(relativePath)")
    }
}

verifyNoStaticLayerEffects()

verifyTransparentFront(
    "App Icon.imagestack/Front.imagestacklayer/Content.imageset/Front-400x240.png",
    width: 400,
    height: 240
)
verifyTransparentFront(
    "App Icon.imagestack/Front.imagestacklayer/Content.imageset/Front-800x480@2x.png",
    width: 800,
    height: 480
)
verifyTransparentFront(
    "App Icon - App Store.imagestack/Front.imagestacklayer/Content.imageset/Front-1280x768.png",
    width: 1_280,
    height: 768
)
verifyTransparentFront(
    "App Icon - App Store.imagestack/Front.imagestacklayer/Content.imageset/Front-2560x1536@2x.png",
    width: 2_560,
    height: 1_536
)

let noteURL = root.appendingPathComponent("docs/brand/douyin-music-note.png")
guard
    let noteData = try? Data(contentsOf: noteURL),
    let note = NSBitmapImageRep(data: noteData),
    note.pixelsWide > 100,
    note.pixelsHigh > note.pixelsWide
else {
    fail("invalid transparent music-note asset")
}
let noteBox = alphaBoundingBox(note)
guard noteBox.width >= CGFloat(note.pixelsWide) * 0.95 else {
    fail("music-note crop retains unused horizontal padding")
}

print("ICON_TEST_OK front-layers=4 note=\(note.pixelsWide)x\(note.pixelsHigh)")
