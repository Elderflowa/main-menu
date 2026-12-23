import SwiftUI

struct RootView: View {
    @EnvironmentObject var app: AppModel

    var body: some View {
        ZStack {
            if app.showStandby {
                StandbyView()
            } else {
                MainContent()
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
    }
}

struct MainContent: View {
    @Environment(\.u) private var u
    @EnvironmentObject var app: AppModel

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            HStack(spacing: 0) {
                Rail()
                VStack(spacing: 0) {
                    TopBar()
                    Group {
                        switch app.tab {
                        case .home: HomeView()
                        case .library: LibraryView()
                        case .settings: SettingsView()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    HintBar()
                }
                .padding(.trailing, 4 * u)
            }
            if let editor = app.editor {
                GameEditor(model: editor)
            }
            if app.showGuide {
                ShortcutGuide()
            }
            if let keyboard = app.keyboard {
                KeyboardOverlay(model: keyboard)
            }
            if let t = app.toast {
                ToastView(toast: t)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: app.toast)
    }
}

struct StandbyView: View {
    @Environment(\.u) private var u
    @EnvironmentObject var app: AppModel

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 6 * u) {
                Image(systemName: "display").font(.system(size: 26 * u))
                Text("Main Menu is on your display").font(.system(size: 14 * u))
                Text("Tap to wake this screen for 20 seconds").font(.system(size: 11 * u))
            }
            .foregroundStyle(Color.white.opacity(0.35))
        }
        .contentShape(Rectangle())
        .onTapGesture { app.wakePhone() }
    }
}

struct Rail: View {
    @Environment(\.u) private var u
    @EnvironmentObject var app: AppModel

    var body: some View {
        VStack(spacing: 10 * u) {
            ButtonBadge(label: "LB")
            ForEach(AppModel.Tab.allCases, id: \.self) { t in
                Button { app.tab = t } label: {
                    Image(systemName: t.symbol)
                        .font(.system(size: 22 * u))
                        .frame(width: 46 * u, height: 46 * u)
                        .foregroundStyle(app.tab == t ? Color.white : Theme.muted)
                        .background(app.tab == t ? Color.white.opacity(0.1) : .clear,
                                    in: RoundedRectangle(cornerRadius: 14 * u, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            ButtonBadge(label: "RB")
        }
        .frame(width: 64 * u)
        .frame(maxHeight: .infinity)
    }
}

struct TopBar: View {
    @Environment(\.u) private var u
    @EnvironmentObject var app: AppModel

    var body: some View {
        HStack {
            Text(app.tab.title).font(.system(size: 17 * u, weight: .medium))
            Spacer()
            if let name = app.controllerName {
                HStack(spacing: 5 * u) {
                    Image(systemName: "gamecontroller.fill")
                    Text(app.controllerBattery.map { "\(name) · \($0)%" } ?? name)
                }
                .font(.system(size: 11 * u))
                .foregroundStyle(Color(hex: "9BD8B0"))
                .padding(.horizontal, 9 * u).padding(.vertical, 4 * u)
                .background(Color(hex: "15241B"), in: Capsule())
            } else {
                HStack(spacing: 5 * u) {
                    Image(systemName: "gamecontroller")
                    Text("No controller")
                }
                .font(.system(size: 11 * u))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 9 * u).padding(.vertical, 4 * u)
                .background(Theme.chip, in: Capsule())
            }
            Text(Date(), style: .time)
                .font(.system(size: 13 * u, weight: .medium))
                .padding(.leading, 8 * u)
        }
        .padding(.top, 8 * u)
        .frame(height: 40 * u)
    }
}

struct ButtonBadge: View {
    @Environment(\.u) private var u
    let label: String

    var body: some View {
        Text(label)
            .font(.system(size: (label.count > 1 ? 10 : 11) * u, weight: .semibold))
            .foregroundStyle(label.count > 1 ? Theme.muted : .white)
            .padding(.horizontal, label.count > 1 ? 6 * u : 0)
            .frame(minWidth: 20 * u, minHeight: 20 * u)
            .background(Theme.chip, in: Capsule())
    }
}

struct HintBar: View {
    @Environment(\.u) private var u
    @EnvironmentObject var app: AppModel

    private var hints: [(String, String)] {
        switch app.tab {
        case .home:
            let base = [("A", "Launch"), ("Y", "Edit"), ("X", "Library")]
            return app.settings.sortRecent ? base : base + [("LT RT", "Move")]
        case .library:
            return app.libraryMode == .catalog
                ? [("A", "Add or remove"), ("X", "My games"), ("Y", "New game"), ("RT", "Search")]
                : [("A", "Edit"), ("X", "Catalog"), ("Y", "New game")]
        case .settings: return [("A", "Change"), ("B", "Home")]
        }
    }

    var body: some View {
        HStack(spacing: 16 * u) {
            Spacer()
            ForEach(hints, id: \.0) { h in
                HintItem(badge: h.0, text: h.1)
            }
            HStack(spacing: 5 * u) {
                ButtonBadge(label: "LB"); ButtonBadge(label: "RB")
                Text("Tabs")
            }
        }
        .font(.system(size: 12 * u))
        .foregroundStyle(Theme.muted)
        .frame(height: 40 * u)
    }
}

struct HintItem: View {
    let badge: String
    let text: String
    @Environment(\.u) private var u

    var body: some View {
        HStack(spacing: 5 * u) {
            ButtonBadge(label: badge)
            Text(text)
        }
    }
}

struct ToastView: View {
    @Environment(\.u) private var u
    let toast: Toast

    var body: some View {
        ZStack {
            Color(hex: toast.colorHex).ignoresSafeArea()
            VStack(spacing: 8 * u) {
                Image(systemName: toast.symbol).font(.system(size: 56 * u))
                Text(toast.title).font(.system(size: 24 * u, weight: .medium))
                Text(toast.subtitle).font(.system(size: 13 * u)).opacity(0.8)
            }
            .multilineTextAlignment(.center)
            .padding(30 * u)
        }
    }
}
