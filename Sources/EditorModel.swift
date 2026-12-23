import SwiftUI
import Photos
import UIKit

/// State and controller handling for the in-app game editor and its art pickers.
@MainActor
final class EditorModel: ObservableObject {
    enum Page { case menu, art, launch, photos, steam }
    enum Row: Hashable {
        case name, genre, method, scheme, probe, found(String), alts, shortcut, guide, bundle, test
        case artMenu, launchMenu, color, symbol, photos, steam, clearArt, save, done, cancel, remove
    }

    static let artColumns = 5

    @Published var draft: Game
    @Published var alts: String
    @Published var index = 0
    @Published var page: Page = .menu
    @Published var status: String?
    @Published var probeResults: [String] = []
    @Published var confirmRemove = false

    // Art pickers
    @Published var artIndex = 0
    @Published var assets: [PHAsset] = []
    @Published var matches: [SteamGridDB.Match] = []
    @Published var matchIndex = 0
    @Published var images: [SteamGridDB.Art] = []
    @Published var loading = false
    @Published var message = ""
    private var artTask: Task<Void, Never>?

    let isNew: Bool
    private let original: Game
    private let originalAlts: String
    private var menuIndex = 0
    private unowned let app: AppModel

    init(app: AppModel, game: Game, isNew: Bool) {
        self.app = app
        self.draft = game
        self.alts = game.altSchemes.joined(separator: ", ")
        self.isNew = isNew
        self.original = game
        self.originalAlts = game.altSchemes.joined(separator: ", ")
    }

    var isList: Bool { page == .menu || page == .art || page == .launch }

    var rows: [Row] {
        switch page {
        case .menu:
            return isNew ? [.name, .artMenu, .launchMenu, .save, .cancel]
                         : [.artMenu, .name, .launchMenu, .done, .remove]
        case .art:
            var r: [Row] = [.photos, .steam]
            if draft.artURL != nil { r.append(.clearArt) }
            return r + [.color, .symbol]
        case .launch:
            var r: [Row] = [.method, .scheme, .probe]
            r += probeResults.map { Row.found($0) }
            return r + [.shortcut, .test, .guide, .alts, .bundle, .genre]
        case .photos, .steam:
            return []
        }
    }

    func title(_ row: Row) -> String {
        switch row {
        case .name: return isNew ? "Name" : "Rename"
        case .genre: return "Genre"
        case .method: return "Launch method"
        case .scheme: return "URL scheme"
        case .probe: return "Find URL schemes on this phone"
        case .found(let s): return "Use \(s)"
        case .alts: return "Alternative schemes"
        case .shortcut: return "App name for the Shortcut"
        case .guide: return "Set up the shared Shortcut"
        case .bundle: return "Bundle ID (reference)"
        case .test: return "Test launch"
        case .color: return "Color"
        case .symbol: return "Icon"
        case .photos: return "Art from Photos"
        case .steam: return "Art from SteamGridDB"
        case .clearArt: return "Use automatic art"
        case .artMenu: return "Change art"
        case .launchMenu: return "Launch settings"
        case .save: return "Save"
        case .done: return "Done"
        case .cancel: return "Cancel"
        case .remove: return confirmRemove ? "Press again to remove" : "Remove from Main Menu"
        }
    }

    func value(_ row: Row) -> String {
        switch row {
        case .name: return draft.name
        case .genre: return draft.genre
        case .method: return draft.method.label
        case .scheme: return draft.uriScheme
        case .alts: return alts
        case .shortcut: return draft.shortcutName
        case .bundle: return draft.bundleID
        case .launchMenu: return draft.methodSummary
        case .steam: return app.settings.sgdbKey.isEmpty ? "Needs a key, see Settings" : ""
        default: return ""
        }
    }

    // MARK: Input

    func handle(_ input: PadInput) {
        if isList { listInput(input) } else { artInput(input) }
    }

    private func listInput(_ input: PadInput) {
        let all = rows
        let row = all[min(index, all.count - 1)]
        switch input {
        case .up: index = max(index - 1, 0); confirmRemove = false
        case .down: index = min(index + 1, all.count - 1); confirmRemove = false
        case .left: step(row, -1)
        case .right: step(row, 1)
        case .a: activate(row)
        case .b: back()
        case .start: save()
        default: break
        }
    }

    /// One level up. Leaving the menu keeps changes to a saved game and discards a new one.
    func back() {
        switch page {
        case .menu:
            if isNew { app.closeEditor() } else { save() }
        case .art, .launch:
            page = .menu
            index = menuIndex
            status = nil
        case .photos, .steam:
            closeArt()
        }
    }

    private func enter(_ sub: Page) {
        menuIndex = index
        page = sub
        index = 0
        status = nil
    }

    private func step(_ row: Row, _ d: Int) {
        func next<T: Equatable>(_ list: [T], _ current: T) -> T {
            let i = list.firstIndex(of: current) ?? 0
            return list[(i + d + list.count) % list.count]
        }
        switch row {
        case .method: draft.method = next(LaunchMethod.allCases, draft.method)
        case .color: draft.colorHex = next(Theme.swatches, draft.colorHex)
        case .symbol: draft.symbol = next(Theme.symbols, draft.symbol)
        default: break
        }
    }

    func activate(_ row: Row) {
        if row != .remove { confirmRemove = false }
        switch row {
        case .artMenu: enter(.art)
        case .launchMenu: enter(.launch)
        case .done: save()
        case .name: type("Name", draft.name) { $0.draft.name = $1 }
        case .genre: type("Genre", draft.genre) { $0.draft.genre = $1 }
        case .method, .color, .symbol: step(row, 1)
        case .scheme: type("URL scheme, for example genshin://", draft.uriScheme) { $0.draft.uriScheme = $1 }
        case .probe:
            probeResults = Launcher.probe()
            status = probeResults.isEmpty
                ? "No known scheme answered."
                : "Pick a result below, then run Test launch."
        case .found(let s):
            draft.uriScheme = s
            draft.method = .urlScheme
            status = "URL scheme set to \(s)"
        case .alts: type("Alternative schemes, comma separated", alts) { $0.alts = $1 }
        case .shortcut: type("App name for the Shortcut", draft.shortcutName) { $0.draft.shortcutName = $1 }
        case .guide: app.showGuide = true
        case .bundle: type("Bundle ID", draft.bundleID) { $0.draft.bundleID = $1 }
        case .test:
            var g = draft
            g.altSchemes = parsedAlts
            Task {
                let via = await Launcher.launch(g)
                status = via.map { "Opened via \($0)" } ?? "Nothing opened. Check the scheme or Shortcut name."
            }
        case .photos: openPhotos()
        case .steam: openSteam()
        case .clearArt:
            draft.artURL = nil
            draft.artManual = nil
            index = max(index - 1, 0)
        case .save: save()
        case .cancel: app.closeEditor()
        case .remove:
            if confirmRemove { app.removeFromEditor(draft) } else { confirmRemove = true }
        }
    }

    private func type(_ title: String, _ text: String, _ set: @escaping (EditorModel, String) -> Void) {
        app.openKeyboard(title: title, text: text) { [weak self] value in
            if let self { set(self, value) }
        }
    }

    private var parsedAlts: [String] {
        alts.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func save() {
        guard !draft.name.trimmingCharacters(in: .whitespaces).isEmpty else {
            status = "Give the game a name first."
            return
        }
        // Nothing changed: don't overwrite art that may have been fetched meanwhile.
        if !isNew && draft == original && alts == originalAlts {
            app.closeEditor()
            return
        }
        var g = draft
        g.altSchemes = parsedAlts
        if g.colorHex.isEmpty { g.colorHex = Theme.colorHex(for: g.name) }
        app.commit(g, isNew: isNew)
        app.closeEditor()
    }

    // MARK: Art pickers

    var artCount: Int { page == .photos ? assets.count : images.count }

    private func artInput(_ input: PadInput) {
        let n = artCount
        let c = Self.artColumns
        switch input {
        case .left: artIndex = max(artIndex - 1, 0)
        case .right: artIndex = max(min(artIndex + 1, n - 1), 0)
        case .up: if artIndex - c >= 0 { artIndex -= c }
        case .down: if artIndex + c < n { artIndex += c } else { artIndex = max(n - 1, 0) }
        case .a: pick(artIndex)
        case .b, .start: closeArt()
        case .x: if page == .steam { searchAgain() }
        case .lb: if page == .steam { switchMatch(-1) }
        case .rb: if page == .steam { switchMatch(1) }
        default: break
        }
    }

    func closeArt() {
        artTask?.cancel()
        loading = false
        if page == .photos || page == .steam { page = .art }
    }

    private func openPhotos() {
        page = .photos
        artIndex = 0
        assets = []
        loading = true
        message = ""
        if PHPhotoLibrary.authorizationStatus(for: .readWrite) == .notDetermined {
            message = "Allow photo access on your iPhone."
            app.wakePhone()
        }
        artTask?.cancel()
        artTask = Task {
            let auth = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            if Task.isCancelled { return }
            loading = false
            guard auth == .authorized || auth == .limited else {
                message = "No photo access. Turn it on in Settings, under Main Menu, Photos."
                return
            }
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            let result = PHAsset.fetchAssets(with: .image, options: options)
            var list: [PHAsset] = []
            result.enumerateObjects { asset, _, _ in list.append(asset) }
            assets = list
            message = list.isEmpty ? "No photos found." : ""
        }
    }

    private func openSteam() {
        guard !app.settings.sgdbKey.isEmpty else {
            status = "Add a SteamGridDB key in Settings first."
            return
        }
        page = .steam
        search(draft.name)
    }

    func searchAgain() {
        type("Game title on SteamGridDB", draft.name) { $0.search($1) }
    }

    private func search(_ term: String) {
        let key = app.settings.sgdbKey
        let q = term.trimmingCharacters(in: .whitespaces)
        artTask?.cancel()
        matches = []
        images = []
        matchIndex = 0
        artIndex = 0
        message = ""
        guard !q.isEmpty else { message = "Press X to search for a title."; return }
        loading = true
        artTask = Task {
            let found = await SteamGridDB.search(q, key: key)
            if Task.isCancelled { return }
            matches = Array(found.prefix(8))
            guard let first = matches.first else {
                loading = false
                message = "No art found. Press X to try another title."
                return
            }
            await load(first.id)
        }
    }

    func switchMatch(_ d: Int) {
        guard matches.count > 1 else { return }
        matchIndex = (matchIndex + d + matches.count) % matches.count
        artIndex = 0
        images = []
        loading = true
        let id = matches[matchIndex].id
        artTask?.cancel()
        artTask = Task { await load(id) }
    }

    private func load(_ id: Int) async {
        let list = await SteamGridDB.grids(gameID: id, key: app.settings.sgdbKey)
        if Task.isCancelled { return }
        images = list
        loading = false
        message = list.isEmpty ? "No art for this title." : ""
    }

    func pick(_ i: Int) {
        if page == .steam {
            guard images.indices.contains(i) else { return }
            draft.artURL = images[i].url
            draft.artManual = true
            finishPick()
        } else {
            guard assets.indices.contains(i), !loading else { return }
            loading = true
            let asset = assets[i]
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 1800, height: 1800),
                                                  contentMode: .aspectFit, options: options) { [weak self] image, _ in
                Task { @MainActor in
                    guard let self, self.page == .photos, self.loading else { return }
                    self.loading = false
                    guard let image, let source = ArtStore.save(image) else {
                        self.message = "Couldn't load that photo."
                        return
                    }
                    self.draft.artURL = source
                    self.draft.artManual = true
                    self.finishPick()
                }
            }
        }
    }

    private func finishPick() {
        page = .art
        status = "Art chosen."
    }
}
