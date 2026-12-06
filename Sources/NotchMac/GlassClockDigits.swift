import AppKit
import CoreText
import SwiftUI

/// The material is clipped to the actual glyph outlines, not to a rectangle
/// behind the time. No authored gradient is used.
struct ClockGlyphs: Shape {
    let text: String
    let size: CGFloat

    func path(in rect: CGRect) -> Path {
        let base = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .heavy)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap {
            NSFont(descriptor: $0, size: size)
        } ?? base
        let ctFont = CTFontCreateWithName(font.fontName as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): ctFont
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes) as CFAttributedString)
        let outline = CGMutablePath()
        for run in (CTLineGetGlyphRuns(line) as? [CTRun] ?? []) {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            var glyphs = Array(repeating: CGGlyph(0), count: count)
            var positions = Array(repeating: CGPoint.zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &positions)
            for i in 0..<count {
                guard let glyph = CTFontCreatePathForGlyph(ctFont, glyphs[i], nil) else { continue }
                outline.addPath(glyph, transform: CGAffineTransform(translationX: positions[i].x, y: positions[i].y))
            }
        }
        let bounds = outline.boundingBoxOfPath
        guard !bounds.isEmpty, !bounds.isNull, rect.width > 0, rect.height > 0 else { return Path() }
        let scale = min(rect.width / bounds.width, rect.height / bounds.height, 1)
        let transform = CGAffineTransform(
            a: scale, b: 0, c: 0, d: -scale,
            tx: rect.minX + (rect.width - bounds.width * scale) / 2 - bounds.minX * scale,
            ty: rect.minY + (rect.height - bounds.height * scale) / 2 + bounds.maxY * scale
        )
        return Path(outline).applying(transform)
    }
}

struct GlassClockDigits: View {
    let text: String
    let size: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let glyphs = ClockGlyphs(text: text, size: size)
        Group {
            if reduceTransparency {
                glyphs.fill(Color.white.opacity(0.9))
            } else if #available(macOS 26.0, *) {
                Color.clear
                    .glassEffect(.regular.tint(.white.opacity(0.68)), in: glyphs)
                    .overlay { glyphs.fill(Color.white.opacity(0.24)) }
            } else {
                glyphs.fill(.regularMaterial)
                    .overlay { glyphs.fill(Color.white.opacity(0.45)) }
                    .overlay { glyphs.stroke(Color.white.opacity(0.25), lineWidth: 0.45) }
            }
        }
        .frame(width: size * (text.count > 5 ? 3.65 : 3.0), height: size * 0.84)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}
