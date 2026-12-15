import SwiftUI
import UIKit

/// Paste a pile of links (Safari "Copy" on a selection, a message, a notes page) and import each one
/// as its own item.
struct BatchImportSheet: View {
    let listID: UUID

    @Environment(WishlistStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var text: String
    @State private var rows: [ImportRow] = []
    @State private var phase: Phase = .choosing
    @State private var notice: String?
    @FocusState private var editorFocused: Bool

    enum Phase { case choosing, importing, finished }

    init(listID: UUID, text: String = "") {
        self.listID = listID
        _text = State(initialValue: text)
    }

    private var summary: BatchImport.Summary { BatchImport.summary(rows) }
    private var selectedCount: Int { rows.filter(\.selected).count }

    private var newRows: [ImportRow] { rows.filter { !$0.duplicate } }
    private var duplicateCount: Int { rows.filter(\.duplicate).count }
    private var picked: [ImportRow] { rows.filter(\.selected) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.wb(.title2, .black))
                        .foregroundStyle(Theme.text)
                    Text(subtitle)
                        .font(.wb(.subheadline, .semibold))
                        .foregroundStyle(Theme.muted)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                CloseButton { dismiss() }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 12)

            Group {
                if rows.isEmpty {
                    pasteStep
                } else if phase == .choosing && newRows.isEmpty {
                    allThereStep
                } else if phase == .choosing {
                    reviewStep
                } else {
                    progressStep
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .background(Theme.background.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Theme.dialogRadius)
        .scrollBounceBehavior(.basedOnSize)
        .onAppear {
            if !text.isEmpty { findLinks() }
        }
    }

    private var title: String {
        switch phase {
        case .choosing: return rows.isEmpty || !newRows.isEmpty ? "Add many gifts" : "Nothing new here"
        case .importing: return "Adding your gifts"
        case .finished: return summary.failed == 0 ? "All done!" : "Almost done"
        }
    }

    private var subtitle: String {
        switch phase {
        case .choosing:
            if rows.isEmpty { return "Paste a page of links and we'll add each one." }
            if newRows.isEmpty { return "Every link is already on this list." }
            return newRows.count == 1 ? "We found 1 new link." : "We found \(newRows.count) new links."
        case .importing: return "You can keep browsing. We'll keep going."
        case .finished: return resultText(summary)
        }
    }

    // MARK: Step 1: paste

    private var pasteStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Button {
                    pasteFromClipboard()
                } label: {
                    Label("Paste what I copied", systemImage: "doc.on.clipboard.fill")
                }
                .buttonStyle(.chunky)

                Text("Or type or paste below")
                    .font(.wb(.footnote, .heavy))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 4)

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $text)
                        .focused($editorFocused)
                        .font(.wb(.body, .semibold))
                        .foregroundStyle(Theme.text)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(minHeight: 160)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if text.isEmpty {
                        Text("Links, a message or a notes page")
                            .font(.wb(.body, .semibold))
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 18)
                            .allowsHitTesting(false)
                    }
                }
                .background(Color.white, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                        .strokeBorder(editorFocused ? Theme.primary : Theme.inputBorder, lineWidth: 2)
                )

                if let notice {
                    Label(notice, systemImage: "exclamationmark.circle.fill")
                        .font(.wb(.subheadline, .bold))
                        .foregroundStyle(Theme.danger)
                }

                Button("Find links") { findLinks() }
                    .buttonStyle(.chunkyWhite)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Label("Tip: in Safari, select part of a page and tap Copy. Every product link in it comes along.", systemImage: "lightbulb.fill")
                    .font(.wb(.footnote, .semibold))
                    .foregroundStyle(Theme.outline)
                    .padding(14)
                    .background(Theme.sunTint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
            .frame(maxWidth: Theme.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: Step 2a: every link already there

    private var allThereStep: some View {
        VStack(spacing: 16) {
            IconBadge(systemImage: "checkmark", tint: Theme.mintTint, ink: Theme.mintInk, size: 84)
                .padding(.top, 24)
            Text(rows.count == 1 ? "You already have it" : "You already have all \(rows.count)")
                .font(.wb(.title3, .black))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Text("Copy some different links and try again.")
                .font(.wb(.subheadline, .semibold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Spacer(minLength: 0)
            Button("Back to my list") { dismiss() }
                .buttonStyle(.chunky)
            Button("Paste other links") {
                withAnimation { rows = []; text = "" }
            }
            .buttonStyle(.chunkyWhite)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .frame(maxWidth: Theme.maxContentWidth)
    }

    // MARK: Step 2b: review

    private var reviewStep: some View {
        ScrollView {
            VStack(spacing: 10) {
                HStack {
                    Text(picked.count == 1 ? "1 picked" : "\(picked.count) picked")
                        .font(.wb(.subheadline, .heavy))
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    Button(picked.count == newRows.count ? "Pick none" : "Pick all") {
                        let all = picked.count != newRows.count
                        for i in rows.indices where !rows[i].duplicate { rows[i].selected = all }
                    }
                    .font(.wb(.subheadline, .heavy))
                    .foregroundStyle(Theme.primaryInk)
                    .frame(minHeight: 44)
                }
                ForEach($rows) { $row in
                    if !row.duplicate {
                        ImportRowView(row: $row)
                    }
                }
                if duplicateCount > 0 {
                    Label(duplicateCount == 1 ? "1 is already on this list, so we'll skip it"
                                              : "\(duplicateCount) are already on this list, so we'll skip them",
                          systemImage: "checkmark.circle.fill")
                        .font(.wb(.subheadline, .bold))
                        .foregroundStyle(Theme.mintInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(Theme.mintTint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
            .frame(maxWidth: Theme.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(picked.count == 1 ? "Add 1 gift" : "Add \(picked.count) gifts") { startImport() }
                .buttonStyle(.chunky)
                .disabled(picked.isEmpty)
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .frame(maxWidth: Theme.maxContentWidth)
                .background(Theme.background.ignoresSafeArea(edges: .bottom))
        }
    }

    // MARK: Step 3: progress

    private var progressStep: some View {
        let s = summary
        let images = imagesByLink
        return ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 12) {
                    Text("\(s.finished) / \(s.total)")
                        .font(.wb(.largeTitle, .black))
                        .foregroundStyle(Theme.text)
                        .contentTransition(.numericText())
                        .accessibilityLabel("\(s.finished) of \(s.total) done")
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.sunken)
                            Capsule().fill(Theme.success)
                                .frame(width: max(18, geo.size.width * CGFloat(s.finished) / CGFloat(max(s.total, 1))))
                                .overlay(alignment: .top) {
                                    Capsule().fill(.white.opacity(0.3)).frame(height: 5).padding(.horizontal, 8).padding(.top, 4)
                                }
                        }
                    }
                    .frame(height: 18)
                    .accessibilityHidden(true)
                }
                .wbCard(padding: 18)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: 10)], spacing: 10) {
                    ForEach(picked) { row in
                        ImportTile(row: row, imageURL: images[WishLogic.linkKey(row.url)] ?? nil)
                    }
                }

                VStack(spacing: 12) {
                    if phase == .importing {
                        Button("Keep browsing") { dismiss() }
                            .buttonStyle(.chunkyWhite)
                    } else {
                        Button("See my list") { dismiss() }
                            .buttonStyle(.chunkyGreen)
                        if s.failed > 0 {
                            Button("Try the failed ones again") { retryFailed() }
                                .buttonStyle(.chunkyWhite)
                        }
                    }
                }
                .padding(.top, 4)

                if phase == .finished {
                    let problems = picked.filter { if case .failed = $0.state { return true } else { return false } }
                    ForEach(problems) { row in
                        if case .failed(let message) = row.state {
                            Label("\(row.host): \(message)", systemImage: "exclamationmark.circle.fill")
                                .font(.wb(.footnote, .bold))
                                .foregroundStyle(Theme.danger)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
            .frame(maxWidth: Theme.maxContentWidth)
            .frame(maxWidth: .infinity)
            .animation(.spring(duration: 0.35), value: s.finished)
        }
    }

    /// Images of the gifts this import has added so far, by link.
    private var imagesByLink: [String: String?] {
        var map: [String: String?] = [:]
        for item in store.list(listID)?.items ?? [] { map[WishLogic.linkKey(item.url)] = item.imageURL }
        return map
    }

    private func resultText(_ s: BatchImport.Summary) -> String {
        var parts = ["\(s.added) added"]
        if s.linkOnly > 0 { parts.append("\(s.linkOnly) need details") }
        if s.failed > 0 { parts.append("\(s.failed) didn't work") }
        return parts.joined(separator: " · ")
    }

    // MARK: Actions

    private func pasteFromClipboard() {
        let pasteboard = UIPasteboard.general
        let pasted = [pasteboard.string, pasteboard.urls?.map(\.absoluteString).joined(separator: "\n")]
            .compactMap { $0 }
            .joined(separator: "\n")
        guard !pasted.isEmpty else {
            notice = "Nothing copied yet. Copy some links first."
            return
        }
        text = pasted
        findLinks()
    }

    private func findLinks() {
        let existing = store.list(listID)?.items ?? []
        let found = BatchImport.rows(from: text, existing: existing)
        if found.isEmpty {
            notice = "We couldn't find any links in that."
            Haptics.warning()
            return
        }
        notice = nil
        editorFocused = false
        withAnimation { rows = found }
    }

    private func startImport() {
        let urls = rows.filter(\.selected).map(\.url)
        run(urls)
    }

    private func retryFailed() {
        let urls = rows.filter { row in
            if row.selected, case .failed = row.state { return true }
            return false
        }.map(\.url)
        for i in rows.indices where urls.contains(rows[i].url) { rows[i].state = .waiting }
        run(urls)
    }

    private func run(_ urls: [String]) {
        guard !urls.isEmpty else { return }
        phase = .importing
        Task {
            await store.importLinks(urls, into: listID, onStart: { url in
                setState(.adding, for: url)
            }, onUpdate: { url, result in
                switch result {
                case .success(let status):
                    setState(status == .full ? .added : .linkOnly, for: url)
                case .failure(let error):
                    let message = (error as? APIError)?.message ?? error.localizedDescription
                    setState(.failed(message), for: url)
                }
            })
            let s = summary
            if s.failed == 0 { Haptics.success() } else { Haptics.warning() }
            withAnimation { phase = .finished }
            store.show(s.added + s.linkOnly == 1 ? "1 gift added" : "\(s.added + s.linkOnly) gifts added", s.failed == 0 ? .success : .info)
        }
    }

    private func setState(_ state: ImportRow.State, for url: String) {
        guard let i = rows.firstIndex(where: { $0.url == url }) else { return }
        withAnimation(.easeOut(duration: 0.2)) { rows[i].state = state }
    }
}

private struct ImportRowView: View {
    @Binding var row: ImportRow

    var body: some View {
        Button {
            row.selected.toggle()
            Haptics.tap()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .black))
                    .foregroundStyle(.white)
                    .opacity(row.selected ? 1 : 0)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(row.selected ? Theme.success : Color.white)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(row.selected ? Theme.successEdge : Theme.inputBorder, lineWidth: 2)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(WishLogic.titleFromURL(row.url) ?? row.detail)
                        .font(.wb(.subheadline, .heavy))
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                    Text(row.host)
                        .font(.wb(.footnote, .semibold))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .wbCard(radius: 18)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(row.selected ? .isSelected : [])
        .accessibilityHint(row.selected ? "Tap to skip" : "Tap to add")
    }
}

/// One square in the progress grid: fills with the product picture as it arrives.
private struct ImportTile: View {
    let row: ImportRow
    let imageURL: String?

    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(fill)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                switch row.state {
                case .added, .linkOnly:
                    if let imageURL {
                        ProductImage(urlString: imageURL)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        Image(systemName: "gift.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.mintInk)
                    }
                case .adding:
                    ProgressView().tint(Theme.primary)
                case .failed:
                    Image(systemName: "xmark").font(.system(size: 18, weight: .black)).foregroundStyle(Theme.danger)
                case .waiting:
                    EmptyView()
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(row.state == .adding ? Theme.primary : Theme.border, lineWidth: 2)
            )
            .transition(.scale)
            .accessibilityHidden(true)
    }

    private var fill: Color {
        switch row.state {
        case .added, .linkOnly: return Theme.mintTint
        case .failed: return Theme.pinkTint
        default: return Color.white
        }
    }
}
