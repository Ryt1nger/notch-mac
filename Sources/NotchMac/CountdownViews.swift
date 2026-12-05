import SwiftUI

struct CountdownPage: View {
    @ObservedObject var store: CountdownStore
    private var editable: Bool { store.value.phase == .ready || store.value.phase == .finished }
    var body: some View {
        GeometryReader { g in
            let diameter = max(76, min(146, g.size.height - 8))
            HStack(spacing: 18) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.10), lineWidth: 4)
                    Circle().trim(from: 0, to: store.value.fraction)
                        .stroke(Color.orange, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.24), value: store.value.fraction)
                    VStack(spacing: 3) {
                        Text(store.text)
                            .font(.system(size: diameter * 0.25, weight: .light, design: .rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                        Text(status)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }.padding(9)
                }.frame(width: diameter, height: diameter)
                VStack(alignment: .leading, spacing: 8) {
                    if editable {
                        HStack(spacing: 5) {
                            durationControl("ч", value: store.value.total / 3600, step: 3600)
                            durationControl("м", value: (store.value.total / 60) % 60, step: 60)
                            durationControl("с", value: store.value.total % 60, step: 1)
                            Spacer(minLength: 0)
                            Button { store.toggleNotifications() } label: {
                                Image(systemName: store.notificationsEnabled ? "bell.fill" : "bell.slash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(store.notificationsEnabled ? Color.orange : Color.secondary)
                            }.buttonStyle(.plain)
                                .help("Уведомления об окончании таймера")
                                .accessibilityLabel("Уведомления об окончании таймера")
                        }
                        HStack(spacing: 5) {
                            ForEach([1, 5, 15, 25], id: \.self) { minutes in
                                Button { store.configure(minutes * 60) } label: {
                                    Text("\(minutes) м")
                                        .font(.system(size: 10, weight: .medium))
                                        .padding(.horizontal, 7).padding(.vertical, 5)
                                        .background(store.value.total == minutes * 60 ? Color.orange.opacity(0.18) : Color.white.opacity(0.07), in: Capsule())
                                        .foregroundStyle(store.value.total == minutes * 60 ? Color.orange : Color.white.opacity(0.8))
                                }.buttonStyle(.plain)
                            }
                        }
                    } else {
                        Text(store.value.phase == .paused ? "Таймер на паузе" : "Осталось времени")
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 8) {
                        Button { store.reset() } label: {
                            Text("Сброс").font(.system(size: 12, weight: .medium))
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                                .background(Color.white.opacity(0.09), in: Capsule())
                        }.buttonStyle(.plain)
                        Button {
                            if store.value.phase == .running { store.pause() } else { store.start() }
                        } label: {
                            Text(actionTitle).font(.system(size: 12, weight: .semibold))
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                                .foregroundStyle(store.value.phase == .running ? Color.orange : Color.green)
                                .background((store.value.phase == .running ? Color.orange : Color.green).opacity(0.14), in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }.frame(maxWidth: 250)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 6)
        }
    }
    private func durationControl(_ unit: String, value: Int, step: Int) -> some View {
        HStack(spacing: 2) {
            Text(String(format: "%02d", value))
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .monospacedDigit()
            Text(unit).font(.system(size: 9)).foregroundStyle(.secondary)
            VStack(spacing: 0) {
                Button { store.configure(store.value.total + step) } label: {
                    Image(systemName: "chevron.up").font(.system(size: 8, weight: .semibold)).frame(width: 14, height: 12)
                }.buttonStyle(.plain).accessibilityLabel("Добавить " + unit)
                Button { store.configure(store.value.total - step) } label: {
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).frame(width: 14, height: 12)
                }.buttonStyle(.plain).accessibilityLabel("Убавить " + unit)
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
    }
    private var status: String {
        switch store.value.phase {
        case .ready: return "Таймер"
        case .running: return "Идёт отсчёт"
        case .paused: return "Пауза"
        case .finished: return "Время вышло"
        }
    }
    private var actionTitle: String {
        switch store.value.phase {
        case .ready, .finished: return "Старт"
        case .running: return "Пауза"
        case .paused: return "Продолжить"
        }
    }
}

struct CompactActivity: View {
    @ObservedObject var countdown: CountdownStore
    @ObservedObject var media: MediaStore
    let cameraWidth: CGFloat
    let height: CGFloat
    var body: some View {
        HStack(spacing: 0) {
            Group {
                if media.track?.playing == true {
                    Artwork(track: media.track, size: max(14, height - 10))
                } else {
                    Image(systemName: countdown.value.phase == .finished ? "bell.fill" : "timer")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(.orange)
                }
            }.frame(maxWidth: .infinity)
            Color.clear.frame(width: cameraWidth)
            Group {
                if countdown.isActive {
                    Text(countdown.text)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(Color.orange)
                } else {
                    Wave(playing: media.track?.playing == true)
                }
            }.frame(maxWidth: .infinity)
        }
    }
}
