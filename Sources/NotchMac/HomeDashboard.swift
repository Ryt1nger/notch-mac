import AppKit
import SwiftUI
import CoreWLAN

struct HomeDashboard: View {
    @ObservedObject var state: NotchState
    @ObservedObject var media: MediaStore
    var body: some View {
        GeometryReader { g in
            let top = max(45, min(76, g.size.height * 0.49))
            let bottom = max(46, g.size.height - top - 7)
            VStack(spacing: 7) {
                HStack(spacing: 12) {
                    LockScreenClock(size: min(45, max(26, top * 0.60)))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Rectangle().fill(Color.white.opacity(0.10)).frame(width: 0.5).padding(.vertical, 8)
                    HStack(spacing: 7) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 5) {
                                Image(systemName: batterySymbol)
                                    .foregroundStyle(state.charging ? Color.green : Color.white)
                                Text("\(state.battery)%").monospacedDigit()
                                WiFiIndicator()
                            }
                            HStack(spacing: 6) {
                                Image(systemName: "laptopcomputer")
                                Text("MacBook Air M2").lineLimit(1)
                            }.foregroundStyle(.secondary)
                        }
                        .font(.system(size: 11, weight: .medium))
                        Spacer(minLength: 0)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 12)
                .frame(height: top)
                HomeMusicRow(media: media)
                    .frame(height: bottom)
            }
        }
    }
    private var batterySymbol: String {
        if state.charging { return "battery.100.bolt" }
        switch state.battery {
        case 0...12: return "battery.0"
        case 13...37: return "battery.25"
        case 38...62: return "battery.50"
        case 63...87: return "battery.75"
        default: return "battery.100"
        }
    }
}

private struct WiFiIndicator: View {
    @State private var on: Bool?
    var body: some View {
        Image(systemName: on == true ? "wifi" : "wifi.slash")
            .foregroundStyle(Color.white.opacity(on == true ? 0.9 : 0.35))
            .opacity(on == nil ? 0 : 1)
            .help(on == true ? "Wi-Fi включён" : "Wi-Fi выключен")
            .task {
                while !Task.isCancelled {
                    on = CWWiFiClient.shared().interface()?.powerOn()
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                }
            }
    }
}

private struct LockScreenClock: View {
    let size: CGFloat
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(alignment: .leading, spacing: 1) {
                Text(context.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.68))
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(context.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)))
                        .font(.system(size: size, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .tracking(-1.6)
                        .foregroundStyle(LinearGradient(stops: [
                            .init(color: Color(white: 0.93), location: 0),
                            .init(color: Color(white: 0.54), location: 0.42),
                            .init(color: Color(white: 0.76), location: 0.57),
                            .init(color: Color(white: 0.96), location: 1)
                        ], startPoint: .top, endPoint: .bottom))
                        .lineLimit(1).minimumScaleFactor(0.55)
                    Text(context.date.formatted(.dateTime.second(.twoDigits)))
                        .font(.system(size: max(10, size * 0.31), weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.32))
                        .monospacedDigit()
                }
            }
        }
    }
}

private struct HomeMusicRow: View {
    @ObservedObject var media: MediaStore
    @State private var dragging = false
    @State private var target = 0.0
    var body: some View {
        GeometryReader { g in
            let art = max(28, min(47, g.size.height - 16))
            HStack(spacing: 10) {
                Artwork(track: media.track, size: art)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(media.track?.title ?? "Яндекс Музыка")
                                .font(.system(size: 12, weight: .semibold)).lineLimit(1)
                            Text(media.track?.artist ?? "Воспроизведение не начато")
                                .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        if let t = media.track {
                            if t.nativeBundle != nil {
                                control("backward.fill", "Предыдущий трек") { media.skip(next: false) }
                                    .disabled(t.commands?.contains(5) != true)
                            } else {
                                control("gobackward.10", "Назад 10 секунд") { media.seek(max(0, t.position - 10)) }
                                    .disabled(!t.canControl)
                            }
                            control(t.playing ? "pause.fill" : "play.fill", "Воспроизведение", primary: true) { media.toggle() }
                                .disabled(!t.canControl)
                            if t.nativeBundle != nil {
                                control("forward.fill", "Следующий трек") { media.skip(next: true) }
                                    .disabled(t.commands?.contains(4) != true)
                            } else {
                                control("goforward.10", "Вперёд 10 секунд") { media.seek(t.position + 10) }
                                    .disabled(!t.canControl)
                            }
                            Wave(playing: t.playing).frame(width: 20)
                        } else {
                            control("arrow.up.right", "Открыть Яндекс Музыку") { media.openMusic() }
                        }
                    }
                    if let t = media.track, t.duration > 0 {
                        GeometryReader { bar in
                            let width = max(1, bar.size.width)
                            let pos = dragging ? target : t.position
                            let fraction = min(1, max(0, pos / t.duration))
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.13))
                                Capsule().fill(Color.white.opacity(0.85)).frame(width: width * fraction)
                            }
                            .frame(height: 3)
                            .frame(maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0)
                                .onChanged { event in
                                    guard t.canControl else { return }
                                    dragging = true
                                    target = min(1, max(0, event.location.x / width)) * t.duration
                                }
                                .onEnded { _ in
                                    if dragging { media.seek(target) }
                                    dragging = false
                                })
                        }.frame(height: 9)
                    } else {
                        Capsule().fill(Color.white.opacity(0.08)).frame(height: 3)
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(width: g.size.width, height: g.size.height)
            .background(Color(white: 0.065), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
    private func control(_ symbol: String, _ label: String, primary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: primary ? 15 : 12, weight: .semibold))
                .frame(width: primary ? 28 : 23, height: 25)
                .background(primary ? Color.white.opacity(0.10) : .clear,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
}
