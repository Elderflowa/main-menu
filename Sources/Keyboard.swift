import SwiftUI
import UIKit

/// On-screen keyboard driven by the controller (modelled on Padio's). Touch works too.
final class KeyboardModel: ObservableObject {
    enum Mode { case lower, upper, symbols }
    enum Result { case none, done, cancel }

    @Published var text: String
    @Published var mode: Mode = .lower
    @Published var row = 1
    @Published var col = 0
    let title: String
    let secure: Bool
    let onDone: (String) -> Void

    static let bottom = ["SHIFT", "SYM", "SPACE", "PASTE", "BACK", "CLEAR", "DONE"]

    init(title: String, text: String, secure: Bool, onDone: @escaping (String) -> Void) {
        self.title = title
        self.text = text
        self.secure = secure
        self.onDone = onDone
    }

    var rows: [[String]] {
        let base: [String]
        switch mode {
        case .lower: base = ["1234567890", "qwertyuiop", "asdfghjkl-", "zxcvbnm._:"]
        case .upper: base = ["1234567890", "QWERTYUIOP", "ASDFGHJKL-", "ZXCVBNM._/"]
        case .symbols: base = ["1234567890", "!@#$%^&*()", "-_=+[]{}:;", "'\"/\\|?,.<>~`"]
        }
        return base.map { $0.map { String($0) } } + [Self.bottom]
    }

    func label(_ key: String) -> String {
        switch key {
        case "SHIFT": return mode == .upper ? "abc" : "ABC"
        case "SYM": return mode == .symbols ? "abc" : "#+="
        case "SPACE": return "space"
        case "PASTE": return "paste"
        case "BACK": return "⌫"
        case "CLEAR": return "clear"
        case "DONE": return "Done"
        default: return key
        }
    }

    func press(_ key: String) -> Result {
        switch key {
        case "SHIFT": mode = mode == .upper ? .lower : .upper
        case "SYM": mode = mode == .symbols ? .lower : .symbols
        case "SPACE": text += " "
        case "PASTE": text += UIPasteboard.general.string ?? ""
        case "BACK": if !text.isEmpty { text.removeLast() }
        case "CLEAR": text = ""
        case "DONE": return .done
        default: text += key
        }
        return .none
    }

    func handle(_ input: PadInput) -> Result {
        let all = rows
        switch input {
        case .up: row = max(row - 1, 0)
        case .down: row = min(row + 1, all.count - 1)
        case .left: col = max(min(col, all[row].count - 1) - 1, 0)
        case .right: col = min(col + 1, all[row].count - 1)
        case .a: return press(all[row][min(col, all[row].count - 1)])
        case .b: return .cancel
        case .x: return press("BACK")
        case .y: return press("SPACE")
        case .lt, .lb: return press("SHIFT")
        case .rt, .rb: return press("SYM")
        case .start: return .done
        }
        return .none
    }
}

struct KeyboardOverlay: View {
    @EnvironmentObject var app: AppModel
    @ObservedObject var model: KeyboardModel
    @Environment(\.u) private var u

    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(spacing: 6 * u) {
                VStack(alignment: .leading, spacing: 2 * u) {
                    Text(model.title)
                        .font(.system(size: 11 * u, weight: .medium))
                        .foregroundStyle(Theme.muted)
                    Text((model.secure ? String(repeating: "•", count: model.text.count) : model.text) + "▏")
                        .font(.system(size: 17 * u, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.head)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 12 * u)
                .padding(.vertical, 7 * u)
                .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10 * u))

                ForEach(Array(model.rows.enumerated()), id: \.offset) { r, line in
                    HStack(spacing: 5 * u) {
                        ForEach(Array(line.enumerated()), id: \.offset) { c, key in
                            keyView(key, selected: r == model.row && c == min(model.col, line.count - 1))
                                .onTapGesture {
                                    model.row = r
                                    model.col = c
                                    app.keyboardResult(model.press(key))
                                }
                        }
                    }
                }

                HStack(spacing: 14 * u) {
                    HintItem(badge: "A", text: "Type")
                    HintItem(badge: "X", text: "Delete")
                    HintItem(badge: "Y", text: "Space")
                    HintItem(badge: "LT", text: "Shift")
                    HintItem(badge: "B", text: "Cancel")
                    HintItem(badge: "☰", text: "Done")
                }
                .font(.system(size: 11 * u))
                .foregroundStyle(Theme.muted)
            }
            .padding(14 * u)
            .frame(width: 560 * u)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20 * u))
        }
    }

    private func keyView(_ key: String, selected: Bool) -> some View {
        let special = KeyboardModel.bottom.contains(key)
        let width: CGFloat = key == "SPACE" ? 130 : (special ? 62 : 38)
        return Text(model.label(key))
            .font(.system(size: (special ? 12 : 16) * u, weight: .semibold))
            .foregroundStyle(selected ? Color.black : Color.white)
            .frame(width: width * u, height: 36 * u)
            .background(selected ? Color.white : Color.white.opacity(special ? 0.18 : 0.09),
                        in: RoundedRectangle(cornerRadius: 8 * u))
            .contentShape(Rectangle())
    }
}
