import AppKit
import SwiftUI

struct NotchGeometry {
    let center: CGFloat
    let top: CGFloat
    let width: CGFloat
    let height: CGFloat
    let maxWidth: CGFloat
    let maxHeight: CGFloat

    init(screen: NSScreen) {
        let f = screen.frame
        let l = screen.auxiliaryTopLeftArea
        let r = screen.auxiliaryTopRightArea
        let physical = screen.safeAreaInsets.top > 0 && l != nil && r != nil
        center = physical ? (l!.maxX + r!.minX) / 2 : f.midX
        width = physical ? max(80, r!.minX - l!.maxX) : 180
        height = physical ? screen.safeAreaInsets.top : 28
        top = f.maxY
        maxWidth = min(780, 2 * min(center - f.minX, f.maxX - center) - 24)
        maxHeight = min(420, f.height * 0.6)
    }

    func frame(width: CGFloat, height: CGFloat) -> CGRect {
        let w = min(maxWidth, max(self.width, width))
        let h = min(maxHeight, max(self.height, height))
        return CGRect(x: center - w/2, y: top-h, width: w, height: h)
    }
}

/// A single silhouette, with concave shoulders attached to the screen edge.
struct NotchShape: Shape {
    var shoulder: CGFloat = 9
    var radius: CGFloat = 12
    func path(in r: CGRect) -> Path {
        let s = min(shoulder, r.width/8, r.height/3)
        let b = min(radius, r.height-s, (r.width-2*s)/2)
        var p = Path()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addLine(to: CGPoint(x: r.maxX, y: 0))
        p.addQuadCurve(to: CGPoint(x: r.maxX-s, y: s), control: CGPoint(x: r.maxX-s, y: 0))
        p.addLine(to: CGPoint(x: r.maxX-s, y: r.maxY-b))
        p.addQuadCurve(to: CGPoint(x: r.maxX-s-b, y: r.maxY), control: CGPoint(x: r.maxX-s, y: r.maxY))
        p.addLine(to: CGPoint(x: s+b, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: s, y: r.maxY-b), control: CGPoint(x: s, y: r.maxY))
        p.addLine(to: CGPoint(x: s, y: s))
        p.addQuadCurve(to: CGPoint(x: 0, y: 0), control: CGPoint(x: s, y: 0))
        p.closeSubpath()
        return p
    }
}
enum NotchMode { case idle, active, expanded }
enum NotchTab: String, CaseIterable {
    case home, media, timer, files, settings
    var icon: String {
        switch self {
        case .home: return "house"
        case .media: return "music.note"
        case .timer: return "timer"
        case .files: return "tray"
        case .settings: return "gearshape"
        }
    }
    var title: String {
        switch self {
        case .home: return "Главная"
        case .media: return "Музыка"
        case .timer: return "Таймер"
        case .files: return "Файлы"
        case .settings: return "Настройки"
        }
    }
}

func eased(_ t: CGFloat) -> CGFloat {
    let x = min(1, max(0, t))
    return x*x*(3-2*x)
}
