#!/usr/bin/env swift
import Foundation
import AppKit

/// Generates a crisp Apple-HIG macOS squircle AppIcon.iconset (all standard resolutions up to 1024x1024).
guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output.iconset>\n", stderr)
    exit(1)
}

let iconsetPath = CommandLine.arguments[1]
let fm = FileManager.default
try? fm.removeItem(atPath: iconsetPath)
try fm.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> Data {
    let size = CGFloat(pixelSize)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext

    cg.setAllowsAntialiasing(true)
    cg.setShouldAntialias(true)

    // macOS Big Sur / Sonoma / Sequoia icon safe inset (~10% padding)
    let inset = size * 0.095
    let rect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = rect.width * 0.225
    let squirclePath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Drop shadow behind squircle
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -size * 0.018), blur: size * 0.04, color: NSColor.black.withAlphaComponent(0.30).cgColor)
    cg.addPath(squirclePath)
    cg.setFillColor(NSColor(calibratedRed: 0.05, green: 0.09, blue: 0.19, alpha: 1.0).cgColor)
    cg.fillPath()
    cg.restoreGState()

    // Clip to squircle for lush Apple-style gradient & glass highlight
    cg.saveGState()
    cg.addPath(squirclePath)
    cg.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        NSColor(calibratedRed: 0.06, green: 0.56, blue: 1.00, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.14, green: 0.30, blue: 0.88, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.08, green: 0.12, blue: 0.34, alpha: 1.0).cgColor
    ] as CFArray
    let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.52, 1.0])!
    cg.drawLinearGradient(
        bgGradient,
        start: CGPoint(x: rect.minX, y: rect.maxY),
        end: CGPoint(x: rect.maxX, y: rect.minY),
        options: []
    )

    // Soft teal ambient glow at top-right (Transparency mode accent)
    let glowColors = [
        NSColor(calibratedRed: 0.25, green: 0.90, blue: 0.85, alpha: 0.42).cgColor,
        NSColor(calibratedRed: 0.25, green: 0.90, blue: 0.85, alpha: 0.0).cgColor
    ] as CFArray
    let glowGrad = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0])!
    cg.drawRadialGradient(
        glowGrad,
        startCenter: CGPoint(x: rect.maxX - rect.width * 0.2, y: rect.maxY - rect.height * 0.18),
        startRadius: 0,
        endCenter: CGPoint(x: rect.maxX - rect.width * 0.2, y: rect.maxY - rect.height * 0.18),
        endRadius: rect.width * 0.65,
        options: []
    )

    // Concentric subtle acoustic ANC rings
    let center = CGPoint(x: size * 0.5, y: size * 0.52)
    for (idx, factor) in [0.27, 0.37, 0.47].enumerated() {
        let r = rect.width * CGFloat(factor)
        cg.setStrokeColor(NSColor.white.withAlphaComponent(0.20 - Double(idx) * 0.05).cgColor)
        cg.setLineWidth(max(1.0, size * 0.008))
        cg.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
    }

    // Draw pair of sleek white stem earbuds (Apple ceramic finish)
    func drawBud(isLeft: Bool) {
        let xSign: CGFloat = isLeft ? -1.0 : 1.0
        let cx = size * 0.5 + xSign * rect.width * 0.165
        let headY = size * 0.58

        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: -size * 0.015), blur: size * 0.035, color: NSColor.black.withAlphaComponent(0.28).cgColor)

        // Stem
        let stemW = rect.width * 0.088
        let stemH = rect.height * 0.31
        let stemX = cx - stemW / 2 - xSign * rect.width * 0.025
        let stemY = headY - stemH - rect.height * 0.01
        let stemRect = CGRect(x: stemX, y: stemY, width: stemW, height: stemH)
        let stemPath = CGPath(roundedRect: stemRect, cornerWidth: stemW * 0.48, cornerHeight: stemW * 0.48, transform: nil)
        cg.addPath(stemPath)
        cg.setFillColor(NSColor(calibratedWhite: 0.96, alpha: 1.0).cgColor)
        cg.fillPath()

        // Head housing
        let headW = rect.width * 0.21
        let headH = rect.height * 0.185
        let headX = cx - headW / 2 + xSign * rect.width * 0.025
        let headRect = CGRect(x: headX, y: headY - headH * 0.45, width: headW, height: headH)
        let headPath = CGPath(roundedRect: headRect, cornerWidth: headH * 0.48, cornerHeight: headH * 0.48, transform: nil)
        cg.addPath(headPath)
        cg.setFillColor(NSColor.white.cgColor)
        cg.fillPath()

        cg.restoreGState()

        // Acoustic vent pill
        let ventW = rect.width * 0.034
        let ventH = rect.height * 0.064
        let ventX = cx - ventW / 2 - xSign * rect.width * 0.022
        let ventY = headY - ventH * 0.2
        let ventPath = CGPath(roundedRect: CGRect(x: ventX, y: ventY, width: ventW, height: ventH), cornerWidth: ventW * 0.5, cornerHeight: ventW * 0.5, transform: nil)
        cg.addPath(ventPath)
        cg.setFillColor(NSColor(calibratedRed: 0.14, green: 0.20, blue: 0.36, alpha: 0.85).cgColor)
        cg.fillPath()
    }

    drawBud(isLeft: true)
    drawBud(isLeft: false)

    // Crisp inner glass rim border
    cg.addPath(squirclePath)
    cg.setStrokeColor(NSColor.white.withAlphaComponent(0.28).cgColor)
    cg.setLineWidth(max(1.0, size * 0.008))
    cg.strokePath()

    cg.restoreGState()
    NSGraphicsContext.restoreGraphicsState()

    return rep.representation(using: .png, properties: [:])!
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in specs {
    let pngData = renderIcon(pixelSize: px)
    let outURL = URL(fileURLWithPath: iconsetPath).appendingPathComponent(filename)
    try pngData.write(to: outURL)
}

print("Generated iconset at \(iconsetPath)")
