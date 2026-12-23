import SwiftUI
import Photos
import UIKit

/// Full-screen editor drawn inside the main UI, so it appears on the external display too.
struct GameEditor: View {
    @EnvironmentObject var app: AppModel
    @ObservedObject var model: EditorModel
    @Environment(\.u) private var u

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 6 * u) {
                HStack(spacing: 10 * u) {
                    Button { model.back() } label: {
                        Image(systemName: "chevron.left").font(.system(size: 15 * u, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    Text(title).font(.system(size: 17 * u, weight: .medium))
                    Spacer()
                }
                .frame(height: 30 * u)
                if model.isList {
                    form
                } else {
                    ArtGrid(model: model)
                }
                hints
            }
            .padding(.horizontal, 24 * u)
            .padding(.top, 8 * u)
        }
    }

    private var title: String {
        switch model.page {
        case .menu: return model.isNew ? "New game" : model.draft.name
        case .art: return "Change art"
        case .launch: return "Launch settings"
        case .photos: return "Choose a photo"
        case .steam: return "Choose art from SteamGridDB"
        }
    }

    private var form: some View {
        HStack(alignment: .top, spacing: 18 * u) {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 5 * u) {
                        ForEach(Array(model.rows.enumerated()), id: \.element) { i, row in
                            rowView(row, selected: i == model.index)
                                .id(row)
                                .onTapGesture { model.index = i; model.activate(row) }
                        }
                    }
                    .padding(2 * u)
                }
                .id(model.page)
                .onChange(of: model.index) { _, new in
                    if model.rows.indices.contains(new) {
                        proxy.scrollTo(model.rows[new], anchor: .center)
                    }
                }
                .onAppear {
                    if model.rows.indices.contains(model.index) {
                        proxy.scrollTo(model.rows[model.index], anchor: .center)
                    }
                }
            }
            VStack(spacing: 8 * u) {
                preview
                if let status = model.status {
                    Text(status)
                        .font(.system(size: 11 * u))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .frame(width: 150 * u)
        }
    }

    private var preview: some View {
        ZStack {
            Color(hex: model.draft.colorHex)
            ArtImage(source: model.draft.artURL) {
                Image(systemName: model.draft.symbol).font(.system(size: 44 * u))
            }
        }
        .frame(width: 130 * u, height: 182 * u)
        .clipShape(RoundedRectangle(cornerRadius: 18 * u, style: .continuous))
    }

    private func rowView(_ row: EditorModel.Row, selected: Bool) -> some View {
        HStack(spacing: 10 * u) {
            Text(model.title(row))
                .font(.system(size: 13 * u, weight: .medium))
                .foregroundStyle(row == .remove ? Color(hex: "E06B6B") : .white)
            Spacer(minLength: 8 * u)
            if row == .color {
                Circle().fill(Color(hex: model.draft.colorHex)).frame(width: 16 * u, height: 16 * u)
            } else if row == .symbol {
                Image(systemName: model.draft.symbol).font(.system(size: 14 * u))
            } else {
                Text(model.value(row))
                    .font(.system(size: 12 * u))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.horizontal, 12 * u)
        .frame(height: 32 * u)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10 * u, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10 * u, style: .continuous)
            .strokeBorder(selected ? app.accent : .clear, lineWidth: 2 * u))
        .contentShape(Rectangle())
    }

    private var hints: some View {
        HStack(spacing: 16 * u) {
            Spacer()
            switch model.page {
            case .menu:
                HintItem(badge: "A", text: "Select")
                HintItem(badge: "B", text: model.isNew ? "Cancel" : "Done")
            case .art, .launch:
                HintItem(badge: "A", text: "Select")
                HintItem(badge: "☰", text: "Save")
                HintItem(badge: "B", text: "Back")
            case .photos:
                HintItem(badge: "A", text: "Use photo")
                HintItem(badge: "B", text: "Back")
            case .steam:
                HintItem(badge: "A", text: "Use art")
                HintItem(badge: "X", text: "Search")
                HintItem(badge: "LB", text: "Previous title")
                HintItem(badge: "RB", text: "Next title")
                HintItem(badge: "B", text: "Back")
            }
        }
        .font(.system(size: 12 * u))
        .foregroundStyle(Theme.muted)
        .frame(height: 34 * u)
    }
}

struct ArtGrid: View {
    @EnvironmentObject var app: AppModel
    @ObservedObject var model: EditorModel
    @Environment(\.u) private var u

    var body: some View {
        VStack(spacing: 6 * u) {
            if model.page == .steam, model.matches.indices.contains(model.matchIndex) {
                Text("\(model.matches[model.matchIndex].name)  (\(model.matchIndex + 1) of \(model.matches.count))")
                    .font(.system(size: 12 * u))
                    .foregroundStyle(Theme.muted)
            }
            if model.loading { ProgressView() }
            if !model.message.isEmpty {
                Text(model.message).font(.system(size: 13 * u)).foregroundStyle(Theme.muted)
            }
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8 * u), count: EditorModel.artColumns),
                              spacing: 8 * u) {
                        if model.page == .photos {
                            ForEach(Array(model.assets.enumerated()), id: \.offset) { i, asset in
                                cell(i) { AssetThumb(asset: asset) }
                            }
                        } else {
                            ForEach(Array(model.images.enumerated()), id: \.offset) { i, art in
                                cell(i) {
                                    ArtImage(source: art.thumb ?? art.url) { Color.gray.opacity(0.25) }
                                }
                            }
                        }
                    }
                    .padding(3 * u)
                }
                .onChange(of: model.artIndex) { _, new in proxy.scrollTo(new, anchor: .center) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cell<Content: View>(_ i: Int, @ViewBuilder content: () -> Content) -> some View {
        Color.clear
            .frame(height: 140 * u)
            .overlay(content())
            .clipShape(RoundedRectangle(cornerRadius: 10 * u, style: .continuous))
            .contentShape(Rectangle())
            .overlay(RoundedRectangle(cornerRadius: 10 * u, style: .continuous)
                .strokeBorder(i == model.artIndex ? app.accent : .clear, lineWidth: 3 * u))
            .onTapGesture { model.artIndex = i; model.pick(i) }
    }
}

struct AssetThumb: View {
    let asset: PHAsset
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.gray.opacity(0.25)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        .onAppear {
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 420, height: 420),
                                                  contentMode: .aspectFill, options: options) { result, _ in
                if let result { DispatchQueue.main.async { image = result } }
            }
        }
    }
}
