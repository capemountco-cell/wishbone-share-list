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

    var body: some View {
        NavigationStack {
            Group {
                if rows.isEmpty {
                    pasteStep
                } else {
                    reviewStep
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Import Links")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if phase != .importing {
                        Button(phase == .finished ? "Done" : "Cancel") { dismiss() }
                            .tint(Theme.text)
                    }
                }
                if !rows.isEmpty && phase == .choosing {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(selectedCount == rows.count ? "Select None" : "Select All") {
                            let all = selectedCount != rows.count
                            for i in rows.indices { rows[i].selected = all }
                        }
                        .tint(Theme.text)
                    }
                }
            }
        }
        .interactiveDismissDisabled(phase == .importing)
        .presentationCornerRadius(Theme.dialogRadius)
        .onAppear {
            if !text.isEmpty { findLinks() }
        }
    }

    // MARK: Step 1: paste

    private var pasteStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Add many items at once")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.text)
                Text("In Safari, select a page, a message or notes with product links and tap Copy. Paste it here and Wishbone imports every link as its own item.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.muted)

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $text)
                        .focused($editorFocused)
                        .font(.system(size: 15))
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(minHeight: 180)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if text.isEmpty {
                        Text("Paste links or text here")
                            .font(.system(size: 15))
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }
                .background(Theme.inputFill)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                        .stroke(editorFocused ? Theme.accent : Theme.inputBorder, lineWidth: editorFocused ? 2 : 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))

                if let notice {
                    Text(notice)
                        .font(.system(size: 14))
                        .foregroundStyle(.red)
                }

                Button {
                    pasteFromClipboard()
                } label: {
                    Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(OutlineButtonStyle(height: 50))

                Button("Find Links") { findLinks() }
                    .buttonStyle(PrimaryButtonStyle(height: 50))
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(18)
            .frame(maxWidth: Theme.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: Step 2: review and import

    private var reviewStep: some View {
        List {
            Section {
                ForEach($rows) { $row in
                    ImportRowView(row: $row, editable: phase == .choosing)
                        .listRowBackground(Color.white)
                }
            } header: {
                Text(headerText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .textCase(nil)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomBar
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(Theme.background.opacity(0.97).ignoresSafeArea(edges: .bottom))
        }
    }

    private var headerText: String {
        let dups = rows.filter(\.duplicate).count
        let found = rows.count == 1 ? "1 link found" : "\(rows.count) links found"
        return dups > 0 ? "\(found) · \(dups) already on this list" : found
    }

    @ViewBuilder
    private var bottomBar: some View {
        switch phase {
        case .choosing:
            Button(selectedCount == 1 ? "Import 1 Item" : "Import \(selectedCount) Items") { startImport() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(selectedCount == 0)
        case .importing:
            let s = summary
            VStack(spacing: 8) {
                ProgressView(value: Double(s.finished), total: Double(max(s.total, 1)))
                    .tint(Theme.primary)
                Text("Importing \(min(s.finished + 1, s.total)) of \(s.total)…")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .contentTransition(.numericText())
            }
            .frame(minHeight: 56)
        case .finished:
            let s = summary
            VStack(spacing: 10) {
                Text(resultText(s))
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                HStack(spacing: 12) {
                    if s.failed > 0 {
                        Button("Retry Failed") { retryFailed() }
                            .buttonStyle(OutlineButtonStyle(height: 50))
                    }
                    Button("Done") { dismiss() }
                        .buttonStyle(PrimaryButtonStyle(height: 50))
                }
            }
        }
    }

    private func resultText(_ s: BatchImport.Summary) -> String {
        var parts = ["\(s.added) added"]
        if s.linkOnly > 0 { parts.append("\(s.linkOnly) saved as link only") }
        if s.failed > 0 { parts.append("\(s.failed) failed") }
        return parts.joined(separator: " · ")
    }

    // MARK: Actions

    private func pasteFromClipboard() {
        let pasteboard = UIPasteboard.general
        let pasted = [pasteboard.string, pasteboard.urls?.map(\.absoluteString).joined(separator: "\n")]
            .compactMap { $0 }
            .joined(separator: "\n")
        guard !pasted.isEmpty else {
            notice = "Your clipboard is empty. Copy some links first."
            return
        }
        text = pasted
        findLinks()
    }

    private func findLinks() {
        let existing = store.list(listID)?.items ?? []
        let found = BatchImport.rows(from: text, existing: existing)
        if found.isEmpty {
            notice = "No links found. Make sure the text includes web addresses."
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
            store.show(s.added + s.linkOnly == 1 ? "1 item imported" : "\(s.added + s.linkOnly) items imported", s.failed == 0 ? .success : .info)
        }
    }

    private func setState(_ state: ImportRow.State, for url: String) {
        guard let i = rows.firstIndex(where: { $0.url == url }) else { return }
        withAnimation(.easeOut(duration: 0.2)) { rows[i].state = state }
    }
}

private struct ImportRowView: View {
    @Binding var row: ImportRow
    let editable: Bool

    var body: some View {
        Button {
            if editable { row.selected.toggle() }
        } label: {
            HStack(spacing: 12) {
                leading
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.host)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text(row.detail)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let caption {
                        Text(caption)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(captionColor)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(row.selected || editable ? 1 : 0.45)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(row.selected ? .isSelected : [])
    }

    @ViewBuilder
    private var leading: some View {
        if editable || !row.selected {
            Image(systemName: row.selected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 22))
                .foregroundStyle(row.selected ? Theme.primary : Theme.inputBorder)
        } else {
            switch row.state {
            case .waiting:
                Image(systemName: "clock").foregroundStyle(Theme.muted)
            case .adding:
                ProgressView().tint(Theme.primary)
            case .added:
                Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(Theme.success)
            case .linkOnly:
                Image(systemName: "link.circle.fill").font(.system(size: 22)).foregroundStyle(Theme.accent)
            case .failed:
                Image(systemName: "exclamationmark.circle.fill").font(.system(size: 22)).foregroundStyle(.red)
            }
        }
    }

    private var caption: String? {
        if row.duplicate && editable { return "Already on this list" }
        guard row.selected else { return nil }
        switch row.state {
        case .linkOnly: return "Saved as link only. Edit it to add details."
        case .failed(let message): return message
        default: return nil
        }
    }

    private var captionColor: Color {
        if case .failed = row.state { return .red }
        return Theme.muted
    }
}
