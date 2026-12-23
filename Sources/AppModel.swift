import SwiftUI
import UIKit

@MainActor
final class AppModel: ObservableObject {
    enum Tab: Int, CaseIterable {
        case home, library, settings
        var title: String { ["Home", "Library", "Settings"][rawValue] }
        var symbol: String { ["house.fill", "books.vertical.fill", "gearshape.fill"][rawValue] }
    }
    enum LibraryMode { case catalog, mine }

    static let shared = AppModel()
    static let columns = 3
    static let settingsCount = 10
    static let catalogURL = URL(string: "https://raw.githubusercontent.com/Semmelstulle/ios-uri-schemes/main/game_list.json")!

    @Published var tab: Tab = .home
    @Published var games: [Game] = []
    @Published var settings = AppSettings() { didSet { save(); applyPower() } }
    @Published var homeIndex = 0
    @Published var libraryMode: LibraryMode = .catalog
    @Published var libIndex = 0
    @Published var settingsIndex = 0
    @Published var query = "" {
        didSet {
            guard query != oldValue else { return }
            libIndex = 0
            scheduleStoreSearch()
        }
    }
    @Published var catalog: [CatalogEntry] = []
    @Published var catalogStatus = "Bundled list"
    @Published var editor: EditorModel?
    @Published var keyboard: KeyboardModel?
    @Published var toast: Toast?
    @Published var controllerName: String?
    @Published var controllerBattery: Int?
    @Published var showGuide = false
    @Published var artStatus = "Run"
    @Published var storeResults: [CatalogEntry] = []
    @Published var searching = false
    @Published var storeStatus = ""
    private var searchTask: Task<Void, Never>?
    private var fetchingArt = false
    @Published var externalConnected = false { didSet { phoneAwake = false; applyPower() } }
    @Published var phoneAwake = false
    private var savedBrightness: CGFloat?
    private var sleepTask: Task<Void, Never>?

    private var pad: PadMonitor?
    private var toastTask: Task<Void, Never>?

    init() {
        load()
        loadCatalog()
        Task { await fetchCatalogIcons() }
        if settings.startOnLast,
           let i = homeGames.indices.max(by: { (homeGames[$0].lastPlayed ?? .distantPast) < (homeGames[$1].lastPlayed ?? .distantPast) }),
           homeGames[i].lastPlayed != nil {
            homeIndex = i
        }
        pad = PadMonitor(
            onInput: { [weak self] input in
                Task { @MainActor in self?.handle(input) }
            },
            onStatus: { [weak self] name, battery in
                Task { @MainActor in
                    self?.controllerName = name
                    self?.controllerBattery = battery
                }
            })
        if !settings.sgdbKey.isEmpty { Task { await fetchArt() } }
    }

    // MARK: Derived

    var showStandby: Bool { externalConnected && settings.dimOnExternal && !phoneAwake }

    var accent: Color { Color(hex: Theme.accents[min(settings.accent, Theme.accents.count - 1)]) }
    var tileWidth: CGFloat { [100, 122, 144][min(settings.tileSize, 2)] }

    /// The order shown on Home. `games` keeps the order the player arranged.
    var homeGames: [Game] {
        guard settings.sortRecent else { return games }
        return games.enumerated().sorted { a, b in
            let x = a.element.lastPlayed ?? .distantPast
            let y = b.element.lastPlayed ?? .distantPast
            return x == y ? a.offset < b.offset : x > y
        }.map { $0.element }
    }

    var selectedGame: Game? {
        let list = homeGames
        return list.indices.contains(homeIndex) ? list[homeIndex] : nil
    }

    private func moveSelected(_ d: Int) {
        let other = homeIndex + d
        guard !settings.sortRecent, games.indices.contains(homeIndex), games.indices.contains(other) else { return }
        games.swapAt(homeIndex, other)
        homeIndex = other
        save()
        tick()
    }

    var filteredCatalog: [CatalogEntry] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return catalog }
        // App Store results first: they have the real names and icons.
        let known = Set(storeResults.map { $0.bundleID.lowercased() })
        let local = catalog.filter {
            ($0.name.localizedCaseInsensitiveContains(q) || $0.bundleID.localizedCaseInsensitiveContains(q))
                && !known.contains($0.bundleID.lowercased())
        }
        return storeResults + local
    }

    private struct StoreResponse: Decodable {
        struct Item: Decodable {
            let trackId: Int?
            let trackName: String?
            let bundleId: String?
            let artworkUrl512: String?
            let artworkUrl100: String?
            let genreIds: [String]?
        }
        let results: [Item]
    }

    private static var storeCountry: String { (Locale.current.region?.identifier ?? "US").lowercased() }

    /// Keeps apps whose name matches what was typed, games first. The store also returns loosely related apps.
    private static func relevant(_ items: [StoreResponse.Item], to q: String) -> [StoreResponse.Item] {
        let words = q.split(separator: " ").map(String.init)
        func matches(_ item: StoreResponse.Item, all: Bool) -> Bool {
            let name = item.trackName ?? ""
            let hit: (String) -> Bool = { name.localizedCaseInsensitiveContains($0) }
            return all ? words.allSatisfy(hit) : words.contains(where: hit)
        }
        func isGame(_ item: StoreResponse.Item) -> Bool { item.genreIds?.contains("6014") == true }
        var list = items.filter { matches($0, all: true) }
        if list.isEmpty { list = items.filter { matches($0, all: false) } }
        // Nothing matches by name (an abbreviation, say), so trust the store and show its games.
        if list.isEmpty { return items.filter(isGame) }
        return list.filter(isGame) + list.filter { !isGame($0) }
    }

    /// Searches the App Store (iTunes Search API) so any installed game can be added, not only the ones in the scheme list.
    func scheduleStoreSearch() {
        searchTask?.cancel()
        storeResults = []
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { searching = false; storeStatus = ""; return }
        searching = true
        storeStatus = "Searching the App Store…"
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            var comps = URLComponents(string: "https://itunes.apple.com/search")!
            comps.queryItems = [
                URLQueryItem(name: "term", value: q),
                URLQueryItem(name: "entity", value: "software"),
                URLQueryItem(name: "limit", value: "50"),
                URLQueryItem(name: "country", value: Self.storeCountry),
            ]
            var found: [CatalogEntry] = []
            var status = "Couldn't reach the App Store"
            if let url = comps.url, let (data, _) = try? await URLSession.shared.data(from: url) {
                if let resp = try? JSONDecoder().decode(StoreResponse.self, from: data) {
                    found = Self.relevant(resp.results, to: q).compactMap { item in
                        guard let name = item.trackName, let bundle = item.bundleId else { return nil }
                        let listed = catalog.first { $0.bundleID.lowercased() == bundle.lowercased() }
                        return CatalogEntry(name: name, bundleID: bundle,
                                            iconURL: item.artworkUrl512 ?? item.artworkUrl100,
                                            schemes: listed?.schemes ?? [], appStoreID: item.trackId)
                    }
                    status = "App Store: \(found.count) result\(found.count == 1 ? "" : "s")"
                } else {
                    status = "Couldn't read the App Store response"
                }
            }
            if Task.isCancelled { return }
            storeResults = found
            libIndex = 0
            storeStatus = status
            searching = false
        }
    }

    /// Most entries in the scheme list have no icon, so look them up in the App Store by ID.
    func fetchCatalogIcons() async {
        let ids = catalog.filter { $0.iconURL == nil }.compactMap { $0.appStoreID }
        var icons: [Int: String] = [:]
        for start in stride(from: 0, to: ids.count, by: 100) {
            let batch = ids[start..<min(start + 100, ids.count)].map { String($0) }.joined(separator: ",")
            var comps = URLComponents(string: "https://itunes.apple.com/lookup")!
            comps.queryItems = [URLQueryItem(name: "id", value: batch),
                                URLQueryItem(name: "country", value: Self.storeCountry)]
            guard let url = comps.url, let (data, _) = try? await URLSession.shared.data(from: url),
                  let resp = try? JSONDecoder().decode(StoreResponse.self, from: data) else { continue }
            for item in resp.results {
                if let id = item.trackId, let icon = item.artworkUrl512 ?? item.artworkUrl100 { icons[id] = icon }
            }
        }
        for i in catalog.indices where catalog[i].iconURL == nil {
            if let id = catalog[i].appStoreID { catalog[i].iconURL = icons[id] }
        }
    }

    var libraryCount: Int { libraryMode == .catalog ? filteredCatalog.count : games.count }

    func isAdded(_ e: CatalogEntry) -> Bool {
        games.contains { (!$0.bundleID.isEmpty && $0.bundleID.lowercased() == e.bundleID.lowercased()) || $0.name == e.name }
    }

    var settingRows: [(title: String, value: String, symbol: String)] {
        [("Accent color", Theme.accentNames[settings.accent], "paintpalette.fill"),
         ("Tile size", ["Small", "Medium", "Large"][settings.tileSize], "square.grid.2x2.fill"),
         ("Sort by recently played", settings.sortRecent ? "On" : "Off", "clock.fill"),
         ("Haptic ticks", settings.haptics ? "On" : "Off", "iphone.radiowaves.left.and.right"),
         ("Start on last played", settings.startOnLast ? "On" : "Off", "play.circle.fill"),
         ("Refresh scheme list", catalogStatus, "arrow.clockwise"),
         ("SteamGridDB key", settings.sgdbKey.isEmpty ? "Not set" : "Set", "key.fill"),
         ("Fetch game art", artStatus, "photo.fill"),
         ("Dim phone on display", settings.dimOnExternal ? "On" : "Off", "display"),
         ("Shortcut setup guide", "Open", "list.number")]
    }

    // MARK: Input

    func handle(_ input: PadInput) {
        if let keyboard {
            keyboardResult(keyboard.handle(input))
            return
        }
        if showGuide {
            switch input {
            case .b, .start: showGuide = false
            case .a: installShortcut()
            case .x: testShortcut()
            case .y: openShortcutCreator()
            default: break
            }
            return
        }
        if let editor {
            editor.handle(input)
            return
        }
        switch input {
        case .lb: cycleTab(-1); return
        case .rb: cycleTab(1); return
        case .b, .start:
            tab = .home
            return
        case .rt where tab == .library:
            searchLibrary()
            return
        default: break
        }
        switch tab {
        case .home: homeInput(input)
        case .library: libraryInput(input)
        case .settings: settingsInput(input)
        }
    }

    private func tick() {
        guard settings.haptics else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func cycleTab(_ d: Int) {
        let n = Tab.allCases.count
        tab = Tab(rawValue: (tab.rawValue + d + n) % n) ?? .home
        tick()
    }

    private func homeInput(_ i: PadInput) {
        switch i {
        case .left: if homeIndex > 0 { homeIndex -= 1; tick() }
        case .right: if homeIndex < games.count { homeIndex += 1; tick() }
        case .a:
            if let g = selectedGame { launch(g) } else { tab = .library }
        case .y:
            if let g = selectedGame { edit(g) }
        case .x:
            tab = .library
        case .lt: moveSelected(-1)
        case .rt: moveSelected(1)
        default: break
        }
    }

    private func libraryInput(_ i: PadInput) {
        let n = libraryCount
        let c = Self.columns
        switch i {
        case .left: if libIndex % c > 0 { libIndex -= 1; tick() }
        case .right: if libIndex % c < c - 1 && libIndex < n - 1 { libIndex += 1; tick() }
        case .up: if libIndex - c >= 0 { libIndex -= c; tick() }
        case .down: if libIndex + c < n { libIndex += c; tick() }
        case .a: activateLibrary()
        case .x:
            libraryMode = libraryMode == .catalog ? .mine : .catalog
            libIndex = 0
        case .y: edit(Game(name: ""), isNew: true)
        default: break
        }
    }

    func activateLibrary() {
        guard libIndex >= 0 else { return }
        if libraryMode == .catalog {
            let list = filteredCatalog
            guard list.indices.contains(libIndex) else { return }
            let entry = list[libIndex]
            if let existing = games.firstIndex(where: { ($0.bundleID == entry.bundleID && !entry.bundleID.isEmpty) || $0.name == entry.name }) {
                games.remove(at: existing)
            } else {
                games.append(entry.makeGame())
            }
            save()
            Task { await fetchArt() }
        } else if games.indices.contains(libIndex) {
            edit(games[libIndex])
        }
        tick()
    }

    private func settingsInput(_ i: PadInput) {
        switch i {
        case .up: if settingsIndex > 0 { settingsIndex -= 1; tick() }
        case .down: if settingsIndex < Self.settingsCount - 1 { settingsIndex += 1; tick() }
        case .a, .right: changeSetting(1)
        case .left: changeSetting(-1)
        default: break
        }
    }

    func changeSetting(_ d: Int) {
        switch settingsIndex {
        case 0: settings.accent = (settings.accent + d + Theme.accents.count) % Theme.accents.count
        case 1: settings.tileSize = (settings.tileSize + d + 3) % 3
        case 2:
            settings.sortRecent.toggle()
            homeIndex = 0
        case 3: settings.haptics.toggle()
        case 4: settings.startOnLast.toggle()
        case 5: Task { await refreshCatalog() }
        case 6:
            openKeyboard(title: "SteamGridDB API key (steamgriddb.com/profile/preferences/api)",
                         text: settings.sgdbKey, secure: true) { [weak self] in self?.saveKey($0) }
        case 7: Task { await fetchArt(force: true) }
        case 8: settings.dimOnExternal.toggle()
        default: showGuide = true
        }
        tick()
    }

    // MARK: Editor and keyboard

    func edit(_ game: Game, isNew: Bool = false) {
        editor = EditorModel(app: self, game: game, isNew: isNew)
    }

    func closeEditor() {
        editor?.closeArt()
        editor = nil
        ArtStore.prune(keeping: games)
    }

    func removeFromEditor(_ game: Game) {
        delete(game)
        closeEditor()
    }

    func openKeyboard(title: String, text: String, secure: Bool = false, onDone: @escaping (String) -> Void) {
        keyboard = KeyboardModel(title: title, text: text, secure: secure, onDone: onDone)
    }

    func keyboardResult(_ result: KeyboardModel.Result) {
        guard let current = keyboard, result != .none else { return }
        keyboard = nil
        if result == .done { current.onDone(current.text) }
    }

    func searchLibrary() {
        libraryMode = .catalog
        openKeyboard(title: "Search the App Store", text: query) { [weak self] in self?.query = $0 }
    }

    // MARK: Games

    func commit(_ game: Game, isNew: Bool) {
        if isNew {
            var game = game
            if game.artURL != nil { game.artManual = true }
            games.append(game)
            homeIndex = homeGames.firstIndex { $0.id == game.id } ?? 0
        } else if let i = games.firstIndex(where: { $0.id == game.id }) {
            var g = game
            let old = games[i]
            if g.artURL != old.artURL, g.artURL != nil, old.artManual != true {
                g.artManual = true            // picked by hand in the editor
            } else if g.artURL == nil {
                g.artManual = nil             // "Use automatic art"
            }
            games[i] = g
        }
        save()
        Task { await fetchArt() }
    }

    /// Lowers brightness and keeps the screen awake while an external display is connected.
    func applyPower(active: Bool = true) {
        let saving = active && externalConnected && settings.dimOnExternal && !phoneAwake
        UIApplication.shared.isIdleTimerDisabled = active && externalConnected
        if saving {
            if savedBrightness == nil { savedBrightness = UIScreen.main.brightness }
            UIScreen.main.brightness = 0.02
        } else if let b = savedBrightness {
            UIScreen.main.brightness = b
            savedBrightness = nil
        }
    }

    func wakePhone() {
        phoneAwake = true
        applyPower()
        sleepTask?.cancel()
        sleepTask = Task {
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            if !Task.isCancelled { phoneAwake = false; applyPower() }
        }
    }

    func installShortcut() {
        if let url = URL(string: "https://www.icloud.com/shortcuts/92e8ce5bf66b4443bb9a1b73baa1bbfa") {
            UIApplication.shared.open(url)
        }
    }

    func openShortcutCreator() {
        if let url = URL(string: "shortcuts://create-shortcut") { UIApplication.shared.open(url) }
    }

    /// Runs the shared Shortcut with the Settings app, which every iPhone has.
    func testShortcut() {
        Task {
            let test = Game(name: "Settings", shortcutName: "Settings", method: .shortcut)
            if await Launcher.launch(test) == nil {
                showToast(Toast(title: "Couldn't run the Shortcut",
                                subtitle: "Check that it is named Main Menu Launch.",
                                symbol: "exclamationmark.triangle.fill", colorHex: "8A2F2F"), seconds: 3)
            }
        }
    }

    func saveKey(_ key: String) {
        settings.sgdbKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if !settings.sgdbKey.isEmpty { Task { await fetchArt(force: true) } } else { artStatus = "Run" }
    }

    func fetchArt(force: Bool = false) async {
        let key = settings.sgdbKey
        guard !key.isEmpty else { artStatus = "No key"; return }
        guard !fetchingArt else { return }
        let todo = games.filter { $0.artManual != true && (force || $0.artURL == nil) }.map { ($0.id, $0.name) }
        guard !todo.isEmpty else { artStatus = "Up to date"; return }
        fetchingArt = true
        artStatus = "Fetching…"
        var found = 0
        for (id, name) in todo {
            guard let art = await SteamGridDB.art(for: name, key: key) else { continue }
            if let i = games.firstIndex(where: { $0.id == id }) {
                if games[i].artManual != true, let p = art.poster { games[i].artURL = p; found += 1 }
                if games[i].iconURL == nil, let ic = art.icon { games[i].iconURL = ic }
                save()
            }
        }
        fetchingArt = false
        artStatus = "Found \(found) of \(todo.count)"
    }

    func delete(_ game: Game) {
        games.removeAll { $0.id == game.id }
        homeIndex = min(homeIndex, games.count)
        libIndex = max(0, min(libIndex, libraryCount - 1))
        save()
        ArtStore.prune(keeping: games)
    }

    func launch(_ game: Game) {
        showToast(Toast(title: game.name, subtitle: "Opening…", symbol: game.symbol, colorHex: game.colorHex), seconds: 1.6)
        Task {
            let via = await Launcher.launch(game)
            if via != nil {
                if let i = games.firstIndex(where: { $0.id == game.id }) {
                    games[i].lastPlayed = Date()
                    games[i].launches += 1
                    save()
                    if settings.sortRecent { homeIndex = 0 }
                }
            } else {
                showToast(Toast(title: "Couldn't open \(game.name)",
                                subtitle: "Check the URL scheme, or the app name and the Main Menu Launch Shortcut. Press Y to edit.",
                                symbol: "exclamationmark.triangle.fill", colorHex: "8A2F2F"), seconds: 3)
            }
        }
    }

    private func showToast(_ t: Toast, seconds: Double) {
        toastTask?.cancel()
        toast = t
        toastTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if !Task.isCancelled { toast = nil }
        }
    }

    // MARK: Persistence

    private static var supportDir: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    private var stateURL: URL { Self.supportDir.appendingPathComponent("deck.json") }
    private var catalogCacheURL: URL { Self.supportDir.appendingPathComponent("game_list.json") }

    private func load() {
        if let data = try? Data(contentsOf: stateURL),
           let p = try? JSONDecoder().decode(Persisted.self, from: data) {
            games = p.games
            settings = p.settings
        } else {
            games = Game.seed
        }
    }

    func save() {
        let p = Persisted(games: games, settings: settings)
        if let data = try? JSONEncoder().encode(p) {
            try? data.write(to: stateURL, options: .atomic)
        }
    }

    // MARK: Catalog

    private static func decode(_ data: Data) -> [CatalogEntry] {
        let list = (try? JSONDecoder().decode([CatalogEntry].self, from: data)) ?? []
        return list.filter { !$0.name.isEmpty }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func loadCatalog() {
        if let data = try? Data(contentsOf: catalogCacheURL) {
            let list = Self.decode(data)
            if !list.isEmpty { catalog = list; catalogStatus = "Cached list"; return }
        }
        if let url = Bundle.main.url(forResource: "game_list", withExtension: "json"),
           let data = try? Data(contentsOf: url) {
            catalog = Self.decode(data)
        }
    }

    func refreshCatalog() async {
        catalogStatus = "Updating…"
        do {
            let (data, response) = try await URLSession.shared.data(from: Self.catalogURL)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let list = Self.decode(data)
            guard !list.isEmpty else { throw URLError(.cannotParseResponse) }
            try data.write(to: catalogCacheURL, options: .atomic)
            catalog = list
            catalogStatus = "Updated, \(list.count) apps"
            await fetchCatalogIcons()
        } catch {
            catalogStatus = "Update failed"
        }
    }
}
