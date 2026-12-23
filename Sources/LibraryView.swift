import SwiftUI

struct LibraryCell: View {
    @Environment(\.u) private var u
    @EnvironmentObject var app: AppModel
    let title: String
    let subtitle: String
    let symbol: String
    let iconURL: String?
    let colorHex: String
    let chip: String
    let chipOn: Bool
    let selected: Bool

    var body: some View {
        HStack(spacing: 10 * u) {
            ZStack {
                Color(hex: colorHex)
                GameIcon(symbol: symbol, iconURL: iconURL, size: 38 * u)
            }
            .frame(width: 38 * u, height: 38 * u)
            .clipShape(RoundedRectangle(cornerRadius: 11 * u, style: .continuous))
            VStack(alignment: .leading, spacing: 1 * u) {
                Text(title).font(.system(size: 13 * u, weight: .medium)).lineLimit(1)
                Text(subtitle).font(.system(size: 11 * u)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            Spacer(minLength: 4 * u)
            Text(chip)
                .font(.system(size: 11 * u))
                .padding(.horizontal, 10 * u).padding(.vertical, 4 * u)
                .foregroundStyle(chipOn ? Color(hex: "8FE0A8") : Color(hex: "C6C6D0"))
                .background(chipOn ? Color(hex: "16301F") : Theme.chip, in: Capsule())
        }
        .padding(10 * u)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16 * u, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16 * u, style: .continuous)
            .strokeBorder(selected ? app.accent : .clear, lineWidth: 2 * u))
    }
}

struct LibraryView: View {
    @Environment(\.u) private var u
    @EnvironmentObject var app: AppModel
    private var cols: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 8 * u), count: AppModel.columns) }

    var body: some View {
        VStack(spacing: 8 * u) {
            HStack(spacing: 8 * u) {
                modeChip("Catalog", .catalog)
                modeChip("My games", .mine)
                if app.libraryMode == .catalog && !app.storeStatus.isEmpty {
                    Text(app.storeStatus).font(.system(size: 11 * u)).foregroundStyle(Theme.muted).lineLimit(1)
                }
                Spacer()
                if app.libraryMode == .catalog {
                    Button { app.searchLibrary() } label: {
                        HStack(spacing: 6 * u) {
                            Image(systemName: "magnifyingglass")
                            Text(app.query.isEmpty ? "Search the App Store" : app.query).lineLimit(1)
                            Spacer(minLength: 4 * u)
                            ButtonBadge(label: "RT")
                        }
                        .font(.system(size: 13 * u))
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 10 * u).padding(.vertical, 6 * u)
                        .frame(width: 220 * u)
                        .background(Theme.card, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: cols, spacing: 8 * u) {
                        if app.libraryMode == .catalog {
                            ForEach(Array(app.filteredCatalog.enumerated()), id: \.element.id) { i, e in
                                let added = app.isAdded(e)
                                LibraryCell(title: e.name,
                                        subtitle: e.schemes.first ?? "No URL scheme, uses a Shortcut",
                                        symbol: "gamecontroller.fill", iconURL: e.iconURL,
                                        colorHex: Theme.colorHex(for: e.name),
                                        chip: added ? "Added" : "Add", chipOn: added,
                                        selected: i == app.libIndex)
                                    .id("c\(i)")
                                    .onTapGesture { app.libIndex = i; app.activateLibrary() }
                            }
                        } else {
                            ForEach(Array(app.games.enumerated()), id: \.element.id) { i, g in
                                LibraryCell(title: g.name, subtitle: g.methodSummary,
                                        symbol: g.symbol, iconURL: g.iconURL, colorHex: g.colorHex,
                                        chip: "Edit", chipOn: false, selected: i == app.libIndex)
                                    .id("m\(i)")
                                    .onTapGesture { app.libIndex = i; app.activateLibrary() }
                                    .contextMenu {
                                        Button { app.edit(g) } label: { Label("Edit", systemImage: "pencil") }
                                        Button(role: .destructive) { app.delete(g) } label: { Label("Remove", systemImage: "trash") }
                                    }
                            }
                        }
                    }
                    .padding(.vertical, 4 * u)
                    .id(app.libraryMode == .catalog ? "grid-catalog" : "grid-mine")
                }
                .id(app.libraryMode == .catalog ? "scroll-catalog" : "scroll-mine")
                .onChange(of: app.libIndex) { _, new in
                    withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo((app.libraryMode == .catalog ? "c" : "m") + "\(new)", anchor: .center) }
                }
            }
        }
        .padding(.bottom, 4 * u)
    }

    private func modeChip(_ title: String, _ mode: AppModel.LibraryMode) -> some View {
        let on = app.libraryMode == mode
        return Button {
            app.libraryMode = mode
            app.libIndex = 0
        } label: {
            Text(title)
                .font(.system(size: 13 * u, weight: on ? .medium : .regular))
                .foregroundStyle(on ? .white : Theme.muted)
                .padding(.horizontal, 14 * u).padding(.vertical, 6 * u)
                .background(on ? Color.white.opacity(0.1) : .clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct SettingsView: View {
    @Environment(\.u) private var u
    @EnvironmentObject var app: AppModel
    private var cols: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 8 * u), count: 2) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8 * u) {
            LazyVGrid(columns: cols, spacing: 8 * u) {
                ForEach(Array(app.settingRows.enumerated()), id: \.offset) { i, row in
                    HStack(spacing: 10 * u) {
                        Image(systemName: row.symbol)
                            .font(.system(size: 20 * u))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 26 * u)
                        Text(row.title).font(.system(size: 14 * u))
                        Spacer(minLength: 4 * u)
                        Text(row.value)
                            .font(.system(size: 11 * u))
                            .foregroundStyle(Color(hex: "C6C6D0"))
                            .padding(.horizontal, 10 * u).padding(.vertical, 4 * u)
                            .background(Theme.chip, in: Capsule())
                    }
                    .padding(10 * u)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 16 * u, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16 * u, style: .continuous)
                        .strokeBorder(i == app.settingsIndex ? app.accent : .clear, lineWidth: 2 * u))
                    .onTapGesture { app.settingsIndex = i; app.changeSetting(1) }
                }
            }
            Text("Scheme data: Semmelstulle/ios-uri-schemes (CC BY 4.0). Game art: SteamGridDB.")
                .font(.system(size: 11 * u))
                .foregroundStyle(Theme.muted)
                .padding(.top, 4 * u)
            Spacer()
        }
        .padding(.bottom, 4 * u)
    }
}
