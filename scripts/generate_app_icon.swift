#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation
import SwiftUI

let args = CommandLine.arguments
guard args.count >= 4 else {
    fputs("Usage: generate_app_icon.swift <source.jpg> <output_1024.png> <output.icns> [qa_preview.png]\n", stderr)
    exit(1)
}

let srcURL = URL(fileURLWithPath: args[1])
let out1024URL = URL(fileURLWithPath: args[2])
let outIcnsURL = URL(fileURLWithPath: args[3])
let qaURL: URL? = args.count >= 5 ? URL(fileURLWithPath: args[4]) : nil

guard let nsImage = NSImage(contentsOf: srcURL),
      let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fputs("Failed to load source image\n", stderr)
    exit(1)
}

// Measured squircle outer rim in 1024x1014 source image:
// Left: 92, Right: 928 (width = 836), Top: 82, Bottom: 920 (height = 838).
// Slight 3px inset eliminates every trace of JPG white corner fringe while keeping the luminous bevel intact.
let cropRect = CGRect(x: 94.0, y: 84.0, width: 832.0, height: 834.0)
guard let cropped = cgImage.cropping(to: cropRect) else {
    fputs("Failed to crop source image\n", stderr)
    exit(1)
}

// Apple macOS Big Sur -> macOS 26/27 standard icon grid:
// 1024x1024 canvas, 824x824 Apple continuous squircle centered at (512, 512)
// Corner radius = 22.5% of 824 (~185.4pt) with SwiftUI `.continuous` curvature.
let canvasSize = 1024
let iconRect = CGRect(x: 100.0, y: 100.0, width: 824.0, height: 824.0)
let squirclePath = RoundedRectangle(cornerRadius: 214.0, style: .continuous)
    .path(in: iconRect)
    .cgPath

func makeRGBA(width: Int, height: Int) -> CGContext {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    return ctx
}

func savePNG(_ image: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fputs("Failed to encode PNG\n", stderr)
        exit(1)
    }
    try! data.write(to: url)
}

// 1. Render final 1024x1024 transparent AppIcon PNG
let ctx = makeRGBA(width: canvasSize, height: canvasSize)
ctx.clear(CGRect(x: 0, y: 0, width: canvasSize, height: canvasSize))

// Subtle macOS-standard soft drop shadow behind the squircle
ctx.saveGState()
ctx.setShadow(
    offset: CGSize(width: 0, height: -12),
    blur: 24,
    color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.24)
)
ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
ctx.addPath(squirclePath)
ctx.fillPath()
ctx.restoreGState()

// Clip to exact squircle and draw the cropped artwork
ctx.saveGState()
ctx.addPath(squirclePath)
ctx.clip()
ctx.draw(cropped, in: iconRect)
ctx.restoreGState()

// Crisp ultra-subtle 1.5px rim stroke to keep edges razor-sharp on both white and dark docks
ctx.saveGState()
ctx.addPath(squirclePath)
ctx.setStrokeColor(CGColor(srgbRed: 0.65, green: 0.70, blue: 0.80, alpha: 0.30))
ctx.setLineWidth(1.5)
ctx.strokePath()
ctx.restoreGState()

guard let final1024 = ctx.makeImage() else {
    fputs("Failed to create final 1024 image\n", stderr)
    exit(1)
}
savePNG(final1024, to: out1024URL)

// 2. Pack Apple multi-resolution .icns container directly using PNG-backed OSType chunks
// Supported on all modern macOS versions (10.7 -> macOS 26/27) and readable by Finder, Dock, and AppKit.
func resizedPNGData(_ image: CGImage, pixels: Int) -> Data {
    let c = makeRGBA(width: pixels, height: pixels)
    c.clear(CGRect(x: 0, y: 0, width: pixels, height: pixels))
    c.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    let scaled = c.makeImage()!
    return NSBitmapImageRep(cgImage: scaled).representation(using: .png, properties: [:])!
}

let icnsEntries: [(String, Int)] = [
    ("icp4", 16),   // 16x16 @1x
    ("ic11", 32),   // 16x16 @2x
    ("icp5", 32),   // 32x32 @1x
    ("ic12", 64),   // 32x32 @2x
    ("ic07", 128),  // 128x128 @1x
    ("ic13", 256),  // 128x128 @2x
    ("ic08", 256),  // 256x256 @1x
    ("ic14", 512),  // 256x256 @2x
    ("ic09", 512),  // 512x512 @1x
    ("ic10", 1024)  // 512x512 @2x
]

var body = Data()
var cachedPNG: [Int: Data] = [:]
for (tag, px) in icnsEntries {
    let pngData = cachedPNG[px] ?? {
        let d = resizedPNGData(final1024, pixels: px)
        cachedPNG[px] = d
        return d
    }()
    body.append(contentsOf: tag.utf8)
    var chunkSize = UInt32(8 + pngData.count).bigEndian
    withUnsafeBytes(of: &chunkSize) { body.append(contentsOf: $0) }
    body.append(pngData)
}

var icnsData = Data()
icnsData.append(contentsOf: "icns".utf8)
var totalSize = UInt32(8 + body.count).bigEndian
withUnsafeBytes(of: &totalSize) { icnsData.append(contentsOf: $0) }
icnsData.append(body)
try! icnsData.write(to: outIcnsURL)

// 3. Optional visual QA preview sheet
if let qaURL {
    let qaW = 1200, qaH = 440
    let qa = makeRGBA(width: qaW, height: qaH)

    qa.setFillColor(CGColor(srgbRed: 0.11, green: 0.12, blue: 0.15, alpha: 1))
    qa.fill(CGRect(x: 0, y: 0, width: 400, height: qaH))

    qa.setFillColor(CGColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 1))
    qa.fill(CGRect(x: 400, y: 0, width: 400, height: qaH))

    qa.setFillColor(CGColor(srgbRed: 0.25, green: 0.30, blue: 0.42, alpha: 1))
    qa.fill(CGRect(x: 800, y: 0, width: 400, height: qaH))

    qa.draw(final1024, in: CGRect(x: 40, y: 60, width: 320, height: 320))
    qa.draw(final1024, in: CGRect(x: 440, y: 60, width: 320, height: 320))
    qa.draw(final1024, in: CGRect(x: 830, y: 156, width: 140, height: 140))
    qa.draw(final1024, in: CGRect(x: 995, y: 190, width: 72, height: 72))
    qa.draw(final1024, in: CGRect(x: 1090, y: 206, width: 36, height: 36))

    if let qaImg = qa.makeImage() {
        savePNG(qaImg, to: qaURL)
    }
}
print("Generated \(out1024URL.path) and \(outIcnsURL.path) (\(icnsData.count) bytes)")
