#!/usr/bin/env swift
// Deterministic CoreGraphics + CoreText renderer for high-DPI 3D prop textures
// and Edwardian dossier archival plates / blueprint schematics.
// Usage: swift tools/render_graphics.swift

import AppKit
import CoreGraphics
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)

func renderPNG(relPath: String, width: Int, height: Int, draw: (CGContext, CGFloat, CGFloat) -> Void) {
    let rep = NSBitmapImageRep(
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
    )!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    cg.setAllowsAntialiasing(true)
    cg.setShouldAntialias(true)
    draw(cg, CGFloat(width), CGFloat(height))
    NSGraphicsContext.restoreGraphicsState()

    let outURL = root.appendingPathComponent(relPath)
    try? FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: outURL)
    print("[render_graphics] Wrote \(relPath) (\(width)x\(height))")
}

func drawCenteredText(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, color: NSColor, fontName: String = "Georgia-Bold", angleDeg: CGFloat = 0) {
    let font = NSFont(name: fontName, size: size) ?? NSFont.boldSystemFont(ofSize: size)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    let str = NSAttributedString(string: text, attributes: attrs)
    let sz = str.size()
    guard let cg = NSGraphicsContext.current?.cgContext else { return }
    cg.saveGState()
    cg.translateBy(x: x, y: y)
    if abs(angleDeg) > 0.01 {
        cg.rotate(by: angleDeg * .pi / 180.0)
    }
    str.draw(at: NSPoint(x: -sz.width / 2.0, y: -sz.height / 2.0))
    cg.restoreGState()
}

func drawLeftText(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, color: NSColor, fontName: String = "Georgia") {
    let font = NSFont(name: fontName, size: size) ?? NSFont.systemFont(ofSize: size)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    let str = NSAttributedString(string: text, attributes: attrs)
    str.draw(at: NSPoint(x: x, y: y))
}

let navy = NSColor(red: 0.063, green: 0.129, blue: 0.227, alpha: 1)
let navyLight = NSColor(red: 0.10, green: 0.19, blue: 0.32, alpha: 1)
let parchment = NSColor(red: 0.955, green: 0.922, blue: 0.835, alpha: 1)
let sepiaBg = NSColor(red: 0.915, green: 0.865, blue: 0.755, alpha: 1)
let ink = NSColor(red: 0.13, green: 0.11, blue: 0.09, alpha: 1)
let sepiaInk = NSColor(red: 0.24, green: 0.17, blue: 0.10, alpha: 1)
let brass = NSColor(red: 0.784, green: 0.635, blue: 0.322, alpha: 1)
let crimson = NSColor(red: 0.64, green: 0.13, blue: 0.11, alpha: 1)
let mutedBlue = NSColor(red: 0.62, green: 0.72, blue: 0.84, alpha: 1)

// 1. 1024x1024 Chadburn & Son Engine Order Telegraph Dial
renderPNG(relPath: "assets/textures/telegraph_dial.png", width: 1024, height: 1024) { cg, w, h in
    let cx = w / 2, cy = h / 2
    ink.setFill()
    cg.fill(CGRect(x: 0, y: 0, width: w, height: h))

    // Cream enamel dial face
    parchment.setFill()
    cg.fillEllipse(in: CGRect(x: 20, y: 20, width: w - 40, height: h - 40))

    // Colored speed sector arcs (left = Ahead dark navy, right = Astern crimson)
    cg.saveGState()
    cg.setLineWidth(48)
    NSColor(red: 0.10, green: 0.18, blue: 0.30, alpha: 0.18).setStroke()
    cg.addArc(center: CGPoint(x: cx, y: cy), radius: 422, startAngle: .pi * 0.5, endAngle: .pi * 1.0, clockwise: false)
    cg.strokePath()
    NSColor(red: 0.68, green: 0.13, blue: 0.11, alpha: 0.20).setStroke()
    cg.addArc(center: CGPoint(x: cx, y: cy), radius: 422, startAngle: 0, endAngle: .pi * 0.5, clockwise: false)
    cg.strokePath()
    cg.restoreGState()

    // Rings
    brass.setStroke()
    cg.setLineWidth(18)
    cg.strokeEllipse(in: CGRect(x: 24, y: 24, width: w - 48, height: h - 48))
    ink.setStroke()
    cg.setLineWidth(6)
    cg.strokeEllipse(in: CGRect(x: 64, y: 64, width: w - 128, height: h - 128))
    cg.setLineWidth(4)
    cg.strokeEllipse(in: CGRect(x: 206, y: 206, width: w - 412, height: h - 412))

    // Radial divider lines
    for deg in [-96.0, -72.0, -48.0, -24.0, 0.0, 24.0, 48.0, 72.0, 96.0] {
        let rad = (90.0 - deg) * .pi / 180.0
        cg.setLineWidth(4)
        ink.setStroke()
        cg.move(to: CGPoint(x: cx + cos(rad) * 306, y: cy + sin(rad) * 306))
        cg.addLine(to: CGPoint(x: cx + cos(rad) * 448, y: cy + sin(rad) * 448))
        cg.strokePath()
    }

    // Order labels (Note: NSGraphicsContext Y is bottom-up, so top is cy + r)
    let items: [(String, CGFloat, NSColor)] = [
        ("FULL", -72, ink), ("HALF", -48, ink), ("SLOW", -24, ink),
        ("STOP", 0, ink),
        ("SLOW", 24, crimson), ("HALF", 48, crimson), ("FULL", 72, crimson),
    ]
    for (lbl, deg, col) in items {
        let rad = (90.0 - deg) * .pi / 180.0
        let r: CGFloat = 376
        drawCenteredText(lbl, x: cx + cos(rad) * r, y: cy + sin(rad) * r, size: 42, color: col, angleDeg: -deg)
    }

    drawCenteredText("AHEAD", x: cx - 190, y: cy - 26, size: 42, color: navy)
    drawCenteredText("ASTERN", x: cx + 190, y: cy - 26, size: 42, color: crimson)
    drawCenteredText("CHADBURN & SON", x: cx, y: cy - 170, size: 36, color: ink)
    drawCenteredText("PATENT TELEGRAPH • LIVERPOOL", x: cx, y: cy - 216, size: 24, color: sepiaInk, fontName: "Georgia")
    drawCenteredText("STAND BY", x: cx, y: cy - 332, size: 34, color: ink)

    brass.setFill()
    cg.fillEllipse(in: CGRect(x: cx - 32, y: cy - 32, width: 64, height: 64))
}

// 2. 1024x640 North Atlantic Track Wall Chart (Marconi Room)
renderPNG(relPath: "assets/textures/atlantic_chart.png", width: 1024, height: 640) { cg, w, h in
    sepiaBg.setFill()
    cg.fill(CGRect(x: 0, y: 0, width: w, height: h))
    sepiaInk.setStroke()
    cg.setLineWidth(5)
    cg.stroke(CGRect(x: 18, y: 18, width: w - 36, height: h - 36))
    cg.setLineWidth(1.5)
    cg.stroke(CGRect(x: 28, y: 28, width: w - 56, height: h - 56))

    // Grid
    NSColor(red: 0.68, green: 0.60, blue: 0.46, alpha: 0.6).setStroke()
    cg.setLineWidth(1)
    for gx in stride(from: 160.0, to: w - 40, by: 140.0) {
        cg.move(to: CGPoint(x: gx, y: 28)); cg.addLine(to: CGPoint(x: gx, y: h - 28)); cg.strokePath()
    }
    for gy in stride(from: 120.0, to: h - 60, by: 110.0) {
        cg.move(to: CGPoint(x: 28, y: gy)); cg.addLine(to: CGPoint(x: w - 28, y: gy)); cg.strokePath()
    }

    // Coasts (Newfoundland left, Ireland right)
    NSColor(red: 0.78, green: 0.70, blue: 0.54, alpha: 1).setFill()
    sepiaInk.setStroke(); cg.setLineWidth(2)
    let nf = CGMutablePath()
    nf.addLines(between: [CGPoint(x: 28, y: 520), CGPoint(x: 175, y: 520), CGPoint(x: 225, y: 440), CGPoint(x: 195, y: 370), CGPoint(x: 120, y: 330), CGPoint(x: 80, y: 260), CGPoint(x: 28, y: 250)])
    nf.closeSubpath()
    cg.addPath(nf); cg.drawPath(using: .fillStroke)

    let ie = CGMutablePath()
    ie.addLines(between: [CGPoint(x: w - 28, y: 510), CGPoint(x: w - 140, y: 485), CGPoint(x: w - 170, y: 420), CGPoint(x: w - 115, y: 355), CGPoint(x: w - 28, y: 335)])
    ie.closeSubpath()
    cg.addPath(ie); cg.drawPath(using: .fillStroke)

    // Dashed Steamship Track
    cg.saveGState()
    navy.setStroke(); cg.setLineWidth(4); cg.setLineDash(phase: 0, lengths: [14, 8])
    cg.move(to: CGPoint(x: w - 130, y: 410))
    cg.addQuadCurve(to: CGPoint(x: 420, y: 300), control: CGPoint(x: 650, y: 385))
    cg.addLine(to: CGPoint(x: 140, y: 235))
    cg.strokePath()
    cg.restoreGState()

    // Ice Zone
    NSColor(red: 0.36, green: 0.54, blue: 0.72, alpha: 0.25).setFill()
    crimson.setStroke(); cg.setLineWidth(2.5)
    cg.fillEllipse(in: CGRect(x: 345, y: 268, width: 150, height: 84))
    cg.strokeEllipse(in: CGRect(x: 345, y: 268, width: 150, height: 84))
    crimson.setFill()
    cg.fillEllipse(in: CGRect(x: 413, y: 293, width: 14, height: 14))

    drawCenteredText("NORTH ATLANTIC STEAMSHIP TRACK — APRIL 1912", x: w / 2, y: h - 68, size: 28, color: sepiaInk)
    drawCenteredText("ICE WARNING ZONE (41°46'N  50°14'W)", x: 420, y: 374, size: 17, color: crimson)
    drawCenteredText("CAPE RACE", x: 118, y: 430, size: 16, color: sepiaInk)
    drawCenteredText("QUEENSTOWN", x: w - 102, y: 420, size: 16, color: sepiaInk)
    drawCenteredText("RMS TITANIC (MGY) — MAIDEN VOYAGE", x: w / 2, y: 64, size: 17, color: sepiaInk, fontName: "Georgia")
}

// 3. 768x540 Marconigram Sheet
renderPNG(relPath: "assets/textures/marconigram_sheet.png", width: 768, height: 540) { cg, w, h in
    parchment.setFill(); cg.fill(CGRect(x: 0, y: 0, width: w, height: h))
    navy.setStroke(); cg.setLineWidth(4)
    cg.stroke(CGRect(x: 20, y: 20, width: w - 40, height: h - 40))
    drawCenteredText("MARCONI INTERNATIONAL MARINE", x: w / 2, y: h - 62, size: 28, color: navy)
    drawCenteredText("COMMUNICATION CO., LTD. — S.S. TITANIC (MGY)", x: w / 2, y: h - 98, size: 17, color: navy, fontName: "Georgia")
    cg.setLineWidth(2); cg.move(to: CGPoint(x: 40, y: h - 122)); cg.addLine(to: CGPoint(x: w - 40, y: h - 122)); cg.strokePath()
    drawLeftText("FROM: S.S. MESABA              TIME: 9:40 PM", x: 46, y: h - 175, size: 22, color: ink, fontName: "Courier-Bold")
    drawLeftText("TO:   CAPTAIN, TITANIC         DATE: APR 14 1912", x: 46, y: h - 215, size: 22, color: ink, fontName: "Courier-Bold")
    drawLeftText("ICE REPORT IN LAT 42N TO 41.25N", x: 46, y: h - 290, size: 23, color: crimson, fontName: "Courier-Bold")
    drawLeftText("LONG 49W TO 50.30W. SAW MUCH HEAVY", x: 46, y: h - 332, size: 23, color: crimson, fontName: "Courier-Bold")
    drawLeftText("PACK ICE AND GREAT NUMBER LARGE", x: 46, y: h - 374, size: 23, color: crimson, fontName: "Courier-Bold")
    drawLeftText("ICEBERGS ALSO FIELD ICE. WEATHER GOOD.", x: 46, y: h - 416, size: 23, color: crimson, fontName: "Courier-Bold")
}

// 4. Dossier Blueprint: Engine Order Telegraph Signal Loop (960x540)
renderPNG(relPath: "assets/media/blueprints/telegraph_schematic.png", width: 960, height: 540) { cg, w, h in
    navy.setFill(); cg.fill(CGRect(x: 0, y: 0, width: w, height: h))
    brass.setStroke(); cg.setLineWidth(3); cg.stroke(CGRect(x: 16, y: 16, width: w - 32, height: h - 32))
    drawCenteredText("CHADBURN ENGINE ORDER TELEGRAPH — SIGNAL LOOP (1912)", x: w / 2, y: h - 54, size: 23, color: parchment)

    for (cx, title, sub) in [(230.0, "NAVIGATING BRIDGE", "Boat Deck (+18.4 m above WL)"), (730.0, "ENGINE ROOM", "Tank Top (−8.9 m below WL)")] {
        navyLight.setFill(); brass.setStroke(); cg.setLineWidth(6)
        cg.fillEllipse(in: CGRect(x: cx - 115, y: 165, width: 230, height: 230))
        cg.strokeEllipse(in: CGRect(x: cx - 115, y: 165, width: 230, height: 230))
        parchment.setFill()
        cg.fillEllipse(in: CGRect(x: cx - 94, y: 186, width: 188, height: 188))
        drawCenteredText("STOP", x: cx, y: 344, size: 16, color: ink)
        drawCenteredText("AHEAD", x: cx - 54, y: 280, size: 15, color: navy)
        drawCenteredText("ASTERN", x: cx + 54, y: 280, size: 15, color: crimson)
        ink.setStroke(); cg.setLineWidth(6)
        cg.move(to: CGPoint(x: cx, y: 280)); cg.addLine(to: CGPoint(x: cx + 58, y: 326)); cg.strokePath()
        crimson.setStroke(); cg.setLineWidth(4)
        cg.move(to: CGPoint(x: cx, y: 280)); cg.addLine(to: CGPoint(x: cx + 52, y: 318)); cg.strokePath()
        drawCenteredText(title, x: cx, y: 112, size: 19, color: parchment)
        drawCenteredText(sub, x: cx, y: 80, size: 15, color: brass, fontName: "Georgia")
    }
    brass.setStroke(); cg.setLineWidth(4)
    cg.move(to: CGPoint(x: 365, y: 316)); cg.addLine(to: CGPoint(x: 595, y: 316)); cg.strokePath()
    drawCenteredText("1. Officer sends order (brass gong) →", x: w / 2, y: 342, size: 16, color: parchment, fontName: "Georgia")
    crimson.setStroke(); cg.setLineWidth(4)
    cg.move(to: CGPoint(x: 595, y: 244)); cg.addLine(to: CGPoint(x: 365, y: 244)); cg.strokePath()
    drawCenteredText("← 2. Engineers reply (red pointer aligns)", x: w / 2, y: 214, size: 16, color: NSColor(red: 0.96, green: 0.72, blue: 0.70, alpha: 1), fontName: "Georgia")
    drawCenteredText("Mechanical chain & wire linkage routed 6 decks down", x: w / 2, y: 170, size: 14, color: mutedBlue, fontName: "Georgia")
}

// 5. Dossier Blueprint: Welin Quadrant Davits Capacity Chart (960x540)
renderPNG(relPath: "assets/media/blueprints/welin_davit_schematic.png", width: 960, height: 540) { cg, w, h in
    navy.setFill(); cg.fill(CGRect(x: 0, y: 0, width: w, height: h))
    brass.setStroke(); cg.setLineWidth(3); cg.stroke(CGRect(x: 16, y: 16, width: w - 32, height: h - 32))
    drawCenteredText("WELIN QUADRANT DAVITS — CAPACITY VS. APRIL 1912 LOAD", x: w / 2, y: h - 54, size: 22, color: parchment)

    let bars: [(String, CGFloat, String, NSColor)] = [
        ("1894 Board of Trade Minimum", 142, "962 seats (16 boats)", NSColor(red: 0.36, green: 0.48, blue: 0.62, alpha: 1)),
        ("Titanic Carried (Apr 1912)", 174, "1,178 seats (20 boats)", brass),
        ("People Aboard (Apr 14)", 330, "~2,224 aboard", crimson),
        ("Welin Davit Max Design", 510, "~3,600+ seats (up to 64 boats)", NSColor(red: 0.18, green: 0.44, blue: 0.38, alpha: 1)),
    ]
    for (idx, item) in bars.enumerated() {
        let y = 395.0 - CGFloat(idx) * 84.0
        drawLeftText(item.0, x: 46, y: y + 8, size: 18, color: parchment)
        item.3.setFill()
        cg.fill(CGRect(x: 340, y: y, width: item.1, height: 38))
        brass.setStroke(); cg.setLineWidth(1.5)
        cg.stroke(CGRect(x: 340, y: y, width: item.1, height: 38))
        if item.1 > 380 {
            drawLeftText(item.2, x: 356, y: y + 8, size: 17, color: parchment, fontName: "Georgia-Bold")
        } else {
            drawLeftText(item.2, x: 352 + item.1, y: y + 8, size: 17, color: parchment, fontName: "Georgia-Bold")
        }
    }
    mutedBlue.setStroke(); cg.setLineWidth(2)
    cg.move(to: CGPoint(x: 340, y: 115)); cg.addLine(to: CGPoint(x: 340, y: 445)); cg.strokePath()
    drawCenteredText("Source: British Wreck Commissioner's Inquiry Report (1912) — Life-Saving Appliances", x: w / 2, y: 58, size: 15, color: mutedBlue, fontName: "Georgia")
}

// 6. Dossier Blueprint: Marconi Suite & Ice Warnings Timeline (960x540)
renderPNG(relPath: "assets/media/blueprints/marconi_wireless_schematic.png", width: 960, height: 540) { cg, w, h in
    navy.setFill(); cg.fill(CGRect(x: 0, y: 0, width: w, height: h))
    brass.setStroke(); cg.setLineWidth(3); cg.stroke(CGRect(x: 16, y: 16, width: w - 32, height: h - 32))
    drawCenteredText("MARCONI WIRELESS SUITE & APRIL 14, 1912 ICE WARNINGS", x: w / 2, y: h - 54, size: 22, color: parchment)

    // Suite floorplan left
    navyLight.setFill(); brass.setStroke(); cg.setLineWidth(2.5)
    cg.fill(CGRect(x: 56, y: 145, width: 340, height: 270))
    cg.stroke(CGRect(x: 56, y: 145, width: 340, height: 270))
    NSColor(red: 0.16, green: 0.25, blue: 0.38, alpha: 1).setFill()
    cg.fill(CGRect(x: 68, y: 275, width: 120, height: 128))
    cg.stroke(CGRect(x: 68, y: 275, width: 120, height: 128))
    drawCenteredText("SILENT CABIN", x: 128, y: 350, size: 14, color: parchment)
    drawCenteredText("5 kW Spark-Gap", x: 128, y: 324, size: 12, color: mutedBlue, fontName: "Georgia")
    NSColor(red: 0.45, green: 0.28, blue: 0.14, alpha: 1).setFill()
    cg.fill(CGRect(x: 204, y: 335, width: 176, height: 64))
    cg.stroke(CGRect(x: 204, y: 335, width: 176, height: 64))
    drawCenteredText("Operating Desk & Key", x: 292, y: 367, size: 14, color: parchment)
    brass.setFill(); cg.fill(CGRect(x: 192, y: 140, width: 78, height: 14))
    drawCenteredText("Boat Deck Door", x: 231, y: 174, size: 14, color: brass)
    drawCenteredText("Boat Deck — Aft of Officers' Quarters", x: 226, y: 112, size: 15, color: mutedBlue, fontName: "Georgia")

    // Timeline right
    drawLeftText("Key April 14 Ice Messages", x: 446, y: 396, size: 20, color: brass, fontName: "Georgia-Bold")
    let msgs: [(String, NSColor)] = [
        ("09:00 · Caronia — Bergs, growlers & field ice", parchment),
        ("13:42 · Baltic — Greek steamer reports ice ahead", parchment),
        ("13:45 · Amerika — Two large icebergs reported", parchment),
        ("19:30 · Californian — Three large bergs sighted", parchment),
        ("21:40 · Mesaba — Heavy pack ice & large bergs", NSColor(red: 0.98, green: 0.72, blue: 0.68, alpha: 1)),
        ("          (Set aside during Cape Race traffic backlog)", mutedBlue),
        ("23:40 · Collision with iceberg", brass),
    ]
    for (i, pair) in msgs.enumerated() {
        drawLeftText(pair.0, x: 446, y: 350.0 - CGFloat(i) * 38.0, size: 16, color: pair.1)
    }
    drawCenteredText("Source: British Wreck Commissioner's Inquiry (1912) & Harold Bride Testimony", x: w / 2, y: 54, size: 14, color: mutedBlue, fontName: "Georgia")
}

// 7-9. Three Sepia Archival Reconstruction Plates (960x540)
func drawArchivalFrame(_ cg: CGContext, _ w: CGFloat, _ h: CGFloat, title: String, subtitle: String) {
    sepiaBg.setFill(); cg.fill(CGRect(x: 0, y: 0, width: w, height: h))
    sepiaInk.setStroke(); cg.setLineWidth(4); cg.stroke(CGRect(x: 20, y: 20, width: w - 40, height: h - 40))
    cg.setLineWidth(1.5); cg.stroke(CGRect(x: 30, y: 30, width: w - 60, height: h - 60))
    drawCenteredText(title, x: w / 2, y: h - 62, size: 22, color: sepiaInk)
    drawCenteredText(subtitle, x: w / 2, y: 54, size: 15, color: sepiaInk, fontName: "Georgia-Italic")
}

renderPNG(relPath: "assets/media/archival/bridge_telegraph_plate.png", width: 960, height: 540) { cg, w, h in
    drawArchivalFrame(cg, w, h, title: "ARCHIVAL RECONSTRUCTION — CHADBURN BRIDGE TELEGRAPH", subtitle: "Technical elevation after 1912 Olympic-class navigating bridge fittings")
    sepiaInk.setFill(); cg.fill(CGRect(x: 416, y: 92, width: 128, height: 22))
    NSColor(red: 0.52, green: 0.39, blue: 0.21, alpha: 1).setFill()
    cg.fill(CGRect(x: 454, y: 114, width: 52, height: 148))
    cg.fillEllipse(in: CGRect(x: 382, y: 232, width: 196, height: 196))
    parchment.setFill(); sepiaInk.setStroke(); cg.setLineWidth(3)
    cg.fillEllipse(in: CGRect(x: 400, y: 250, width: 160, height: 160))
    cg.strokeEllipse(in: CGRect(x: 400, y: 250, width: 160, height: 160))
    drawCenteredText("STOP", x: 480, y: 382, size: 16, color: sepiaInk)
    drawCenteredText("AHEAD", x: 432, y: 330, size: 13, color: sepiaInk)
    drawCenteredText("ASTERN", x: 528, y: 330, size: 13, color: crimson)
    sepiaInk.setStroke(); cg.setLineWidth(6)
    cg.move(to: CGPoint(x: 480, y: 330)); cg.addLine(to: CGPoint(x: 480, y: 392)); cg.strokePath()
    crimson.setStroke(); cg.setLineWidth(4)
    cg.move(to: CGPoint(x: 480, y: 330)); cg.addLine(to: CGPoint(x: 534, y: 364)); cg.strokePath()
}

renderPNG(relPath: "assets/media/archival/welin_davits_plate.png", width: 960, height: 540) { cg, w, h in
    drawArchivalFrame(cg, w, h, title: "ARCHIVAL RECONSTRUCTION — WELIN QUADRANT DAVITS", subtitle: "Technical elevation after Harland & Wolff 1912 Boat Deck davit arrangement")
    sepiaInk.setStroke(); cg.setLineWidth(5)
    cg.move(to: CGPoint(x: 90, y: 126)); cg.addLine(to: CGPoint(x: 870, y: 126)); cg.strokePath()
    // Curved davit arms
    cg.setLineWidth(11); cg.setLineCap(.round)
    cg.move(to: CGPoint(x: 215, y: 126)); cg.addLine(to: CGPoint(x: 215, y: 340)); cg.addQuadCurve(to: CGPoint(x: 275, y: 390), control: CGPoint(x: 215, y: 390)); cg.strokePath()
    cg.move(to: CGPoint(x: 745, y: 126)); cg.addLine(to: CGPoint(x: 745, y: 340)); cg.addQuadCurve(to: CGPoint(x: 685, y: 390), control: CGPoint(x: 745, y: 390)); cg.strokePath()
    // Lifeboat hull
    parchment.setFill(); cg.setLineWidth(4)
    let boat = CGMutablePath()
    boat.move(to: CGPoint(x: 245, y: 278)); boat.addLine(to: CGPoint(x: 715, y: 278))
    boat.addQuadCurve(to: CGPoint(x: 480, y: 190), control: CGPoint(x: 680, y: 190))
    boat.addQuadCurve(to: CGPoint(x: 245, y: 278), control: CGPoint(x: 280, y: 190))
    boat.closeSubpath()
    cg.addPath(boat); cg.drawPath(using: .fillStroke)
    drawCenteredText("30 ft WOODEN LIFEBOAT (65 PERSONS)", x: 480, y: 236, size: 19, color: sepiaInk)
}

renderPNG(relPath: "assets/media/archival/marconi_cabin_plate.png", width: 960, height: 540) { cg, w, h in
    drawArchivalFrame(cg, w, h, title: "ARCHIVAL RECONSTRUCTION — MARCONI OPERATING DESK", subtitle: "Based on RMS Olympic's near-identical Marconi Room & Harold Bride's 1912 testimony")
    NSColor(red: 0.44, green: 0.28, blue: 0.14, alpha: 1).setFill(); sepiaInk.setStroke(); cg.setLineWidth(3)
    cg.fill(CGRect(x: 140, y: 190, width: 680, height: 26)); cg.stroke(CGRect(x: 140, y: 190, width: 680, height: 26))
    cg.fill(CGRect(x: 170, y: 100, width: 32, height: 90)); cg.fill(CGRect(x: 758, y: 100, width: 32, height: 90))
    // Tuner + Copper Coil + Key + Marconigram
    cg.fill(CGRect(x: 195, y: 216, width: 165, height: 112)); cg.stroke(CGRect(x: 195, y: 216, width: 165, height: 112))
    brass.setFill()
    cg.fillEllipse(in: CGRect(x: 224, y: 254, width: 38, height: 38)); cg.fillEllipse(in: CGRect(x: 294, y: 254, width: 38, height: 38))
    NSColor(red: 0.68, green: 0.36, blue: 0.18, alpha: 1).setFill()
    cg.fill(CGRect(x: 405, y: 236, width: 168, height: 68)); cg.stroke(CGRect(x: 405, y: 236, width: 168, height: 68))
    parchment.setFill()
    cg.fill(CGRect(x: 690, y: 216, width: 102, height: 36)); cg.stroke(CGRect(x: 690, y: 216, width: 102, height: 36))
    drawCenteredText("TUNER", x: 277, y: 350, size: 15, color: sepiaInk)
    drawCenteredText("INDUCTION COIL", x: 489, y: 328, size: 15, color: sepiaInk)
    drawCenteredText("ICE MSG", x: 741, y: 234, size: 13, color: crimson)
}
