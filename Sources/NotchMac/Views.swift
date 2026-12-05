import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct NotchView: View {
    @ObservedObject var state: NotchState
    @ObservedObject var media: MediaStore
    @State private var seeking = false
    @State private var seekPosition = 0.0
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                NotchShape().fill(.black)
                switch state.mode {
                case .idle: Color.clear
                case .active: compact
                case .expanded: expanded
                }
            }
            .clipShape(NotchShape())
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }
    private var compact: some View {
        HStack(spacing: 0) {
            Artwork(track: media.track, size: max(14, state.notchHeight-10))
                .frame(maxWidth: .infinity)
            Color.clear.frame(width: state.notchWidth)
            Wave(playing: media.track?.playing == true)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 9)
        .frame(height: state.notchHeight)
        .accessibilityLabel("Яндекс Музыка")
    }
    private var expanded: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                HStack(spacing: 16) { nav(.home); nav(.media) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: state.notchWidth)
                HStack(spacing: 16) {
                    nav(.files); nav(.settings)
                    iconButton(state.pinned ? "pin.fill" : "pin", label: "Закрепить") { state.pinned.toggle() }
                        .foregroundStyle(state.pinned ? .white : .secondary)
                }.frame(maxWidth: .infinity, alignment: .trailing)
            }.frame(height: state.notchHeight)
            Group {
                switch state.tab {
                case .home: home
                case .media: mediaPage
                case .files: filesPage
                case .settings: settingsPage
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 13)
    }
    private func nav(_ tab: NotchTab) -> some View {
        let selected = state.tab == tab
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) { state.tab = tab }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(selected ? 0.98 : 0.46))
                Circle()
                    .fill(Color.white.opacity(selected ? 0.88 : 0))
                    .frame(width: 3, height: 3)
            }
            .frame(width: 23, height: 27)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(tab.title)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium)).frame(width: 22, height: 25)
        }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
    private func tile<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: 19, style: .continuous)
                            .fill(Color.black.opacity(0.54))
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.14), .white.opacity(0.025)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 0.5
                    )
                    .allowsHitTesting(false)
            }
    }
    private var home: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(context.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)))
                                .font(.system(size: 48, weight: .ultraLight, design: .rounded))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Text(context.date.formatted(.dateTime.second(.twoDigits)))
                                .font(.system(size: 18, weight: .light, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(Color.white.opacity(0.38))
                        }
                        Text(context.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                HStack(spacing: 6) {
                    Image(systemName: state.charging ? "battery.100.bolt" : "battery.75")
                        .foregroundStyle(state.charging ? Color.green : Color.white.opacity(0.7))
                    Text("\(state.battery)%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }.font(.system(size: 11, weight: .medium))
                    .padding(.top, 5)
            }
            .frame(minWidth: 126, maxWidth: 218, maxHeight: .infinity, alignment: .leading)
            Rectangle()
                .fill(Color.white.opacity(0.09))
                .frame(width: 0.5)
                .padding(.vertical, 11)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Artwork(track: media.track, size: 38)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(media.track?.title ?? "Яндекс Музыка")
                            .font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        Text(media.track?.artist ?? "Не играет")
                            .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if let track = media.track, track.canControl {
                        iconButton(track.playing ? "pause.fill" : "play.fill", label: "Воспроизведение") { media.toggle() }
                    } else {
                        iconButton("arrow.up.right", label: "Открыть музыку") { media.openMusic() }
                    }
                }
                Rectangle().fill(Color.white.opacity(0.07)).frame(height: 0.5)
                Button { withAnimation(.easeInOut(duration: 0.18)) { state.tab = .files } } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "tray")
                            .font(.system(size: 15, weight: .light))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Файлы").font(.system(size: 12, weight: .medium))
                            Text(state.files.isEmpty ? "Перетащите сюда" : state.files[0].lastPathComponent)
                                .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Text("\(state.files.count)")
                            .font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
                        acceptFiles(providers)
                    }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
    private var mediaPage: some View {
        tile {
            if let t = media.track {
                HStack(spacing: 16) {
                    Artwork(track: t, size: 76)
                    VStack(alignment: .leading, spacing: 7) {
                        Text(t.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                        Text(t.artist).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                        if let source = t.sourceName { Text(source).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1) }
                        if t.duration > 0 {
                            Slider(value: Binding(get: { min(seeking ? seekPosition : t.position, t.duration) }, set: { seekPosition = $0 }), in: 0...t.duration, onEditingChanged: { editing in
                                if editing { seekPosition = min(t.position, t.duration); seeking = true }
                                else { seeking = false; media.seek(seekPosition) }
                            })
                                .controlSize(.small).disabled(!t.canControl)
                            HStack {
                                Text(time(t.position)); Spacer(); Text(time(t.duration))
                            }.font(.system(size: 10)).foregroundStyle(.secondary).monospacedDigit()
                        }
                        HStack {
                            if t.nativeBundle != nil {
                                iconButton("backward.fill", label: "Предыдущий трек") { media.skip(next: false) }.disabled(t.commands?.contains(5) != true)
                            } else {
                                iconButton("gobackward.10", label: "Назад 10 секунд") { media.seek(max(0, t.position-10)) }.disabled(!t.canControl)
                            }
                            iconButton(t.playing ? "pause.fill" : "play.fill", label: "Пауза или play") { media.toggle() }.disabled(!t.canControl)
                            if t.nativeBundle != nil {
                                iconButton("forward.fill", label: "Следующий трек") { media.skip(next: true) }.disabled(t.commands?.contains(4) != true)
                            } else {
                                iconButton("goforward.10", label: "Вперёд 10 секунд") { media.seek(t.position+10) }.disabled(!t.canControl)
                            }
                            Spacer()
                            Wave(playing: t.playing)
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Яндекс Музыка").font(.system(size: 15, weight: .semibold))
                    Text(media.status).font(.system(size: 11)).foregroundStyle(.secondary)
                    Button { media.openMusic() } label: {
                        Label("Открыть Яндекс Музыку", systemImage: "arrow.up.right")
                            .font(.system(size: 12, weight: .medium))
                    }.buttonStyle(.plain).foregroundStyle(.white)
                    Text("Веб-режим включается отдельно в настройках.")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
        }
    }
    private var filesPage: some View {
        HStack(spacing: 8) {
            tile {
                Button {
                    if let url = URL(string: "file:///System/Library/CoreServices/Finder.app/Contents/Applications/AirDrop.app") {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: "airdrop").font(.system(size: 29, weight: .light)).foregroundStyle(.blue)
                        Text("AirDrop").font(.system(size: 12, weight: .medium))
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }.buttonStyle(.plain)
            }.frame(width: 106)
            tile {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Файлы").font(.system(size: 12, weight: .semibold))
                        Spacer()
                        iconButton("plus", label: "Добавить файлы") { state.chooseFiles() }
                    }
                    if state.files.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "tray.and.arrow.down").font(.system(size: 22, weight: .light))
                            Text("Перетащите файлы сюда").font(.system(size: 11)).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                ForEach(state.files, id: \.self) { url in
                                    VStack(spacing: 4) {
                                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().aspectRatio(contentMode: .fit).frame(width: 35, height: 35)
                                        Text(url.lastPathComponent).font(.system(size: 10)).lineLimit(1).truncationMode(.middle)
                                    }.frame(width: 72)
                                    .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
                                    .onDrag { NSItemProvider(object: url as NSURL) }
                                    .contextMenu {
                                        Button("Открыть") { NSWorkspace.shared.open(url) }
                                        Button("Показать в Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                                        Button("Убрать из трея") { state.remove(url) }
                                    }
                                }
                            }.padding(.vertical, 4)
                        }
                    }
                }
            }
            .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
                acceptFiles(providers)
            }
        }
    }
    private func acceptFiles(_ providers: [NSItemProvider]) -> Bool {
        for p in providers {
            _ = p.loadObject(ofClass: NSURL.self) { item, _ in
                if let u = item as? URL { DispatchQueue.main.async { state.add(u) } }
            }
        }
        return !providers.isEmpty
    }
    private var settingsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                setting("Активная чёлка · ширина", $state.activeExtra, 48...200, suffix: "pt")
                setting("Раскрытая панель · ширина", $state.expandedWidth, 480...780, suffix: "pt")
                setting("Раскрытая панель · высота", $state.expandedHeight, 180...380, suffix: "pt")
                setting("Анимация", $state.duration, 0.1...0.6, suffix: "с")
                setting("Задержка закрытия", $state.collapseDelay, 0...1.5, suffix: "с")
                Button("Сбросить размеры") { state.resetSizes() }.buttonStyle(.plain).foregroundStyle(.cyan).font(.system(size: 11))
                Toggle("Веб-интеграция музыки", isOn: $media.enabled).toggleStyle(.switch).controlSize(.small)
            }.padding(.horizontal, 6)
        }
    }
    private func setting(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, suffix: String) -> some View {
        HStack(spacing: 8) {
            Text(name).font(.system(size: 10)).frame(width: 156, alignment: .leading)
            Slider(value: value, in: range).controlSize(.small)
            Text(String(format: suffix == "с" ? "%.2f" : "%.0f", value.wrappedValue) + " " + suffix)
                .font(.system(size: 10)).monospacedDigit().foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
        }
    }
    private func time(_ v: Double) -> String {
        let n = max(0, Int(v))
        return String(format: "%d:%02d", n/60, n%60)
    }
}

struct Artwork: View {
    let track: Track?
    let size: CGFloat
    var body: some View {
        Group {
            if let data = track?.artworkData, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFill()
            } else if let url = track?.imageURL {
                AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { fallback }
            } else { fallback }
        }.frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: max(3, size*0.17)))
    }
    private var fallback: some View {
        ZStack { Color(white: 0.16); Image(systemName: "music.note").font(.system(size: size*0.45)).foregroundStyle(.secondary) }
    }
}

/// Decorative playback activity, not audio amplitude.
struct Wave: View {
    let playing: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0/15, paused: !playing)) { context in
            HStack(spacing: 2) {
                ForEach(0..<5) { i in
                    let h = playing ? 4 + 10 * abs(sin(context.date.timeIntervalSinceReferenceDate*5.5 + Double(i)*1.3)) : 3
                    Capsule().fill(Color.white.opacity(0.85)).frame(width: 2, height: h)
                }
            }.frame(height: 17)
        }.accessibilityLabel("Индикатор воспроизведения")
    }
}
