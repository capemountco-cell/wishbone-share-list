import SwiftUI

/// "Change photo": shows photos of this product (the store's own first) so the person can pick the right colour.
struct PhotoPickerSheet: View {
    let listID: UUID
    let item: WishItem

    @Environment(WishlistStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private enum Phase: Equatable {
        case loading
        case loaded([PhotoChoice])
        case failed(String)
    }

    @State private var phase: Phase = .loading
    @State private var picked: String?
    @State private var broken: Set<String> = []
    @State private var saving = false

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    content
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 16)
            }
            footer
        }
        .background(Theme.background.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Theme.dialogRadius)
        .scrollBounceBehavior(.basedOnSize)
        .task { await load() }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Change photo")
                    .font(.wb(.title2, .black))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                Text("Pick the one in your colour. Photos from \(item.displayBrand == "Unknown" ? "the store" : item.displayBrand) come first.")
                    .font(.wb(.subheadline, .bold))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            CloseButton { dismiss() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            VStack(spacing: 12) {
                ProgressView().controlSize(.large).tint(Theme.primary)
                Text("Finding photos…")
                    .font(.wb(.body, .heavy))
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 260)
            .accessibilityElement(children: .combine)
        case .failed(let message):
            emptyState(icon: "wifi.exclamationmark", title: "Couldn't load photos", text: message, retry: true)
        case .loaded(let all):
            let photos = all.filter { !broken.contains($0.url) }
            if photos.isEmpty {
                emptyState(icon: "photo.on.rectangle.angled", title: "No photos found", text: "The store didn't share any photos of this one. You can keep the gift icon instead.", retry: false)
            } else {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(photos) { photo in
                        tile(photo)
                    }
                }
            }
        }
    }

    private func tile(_ photo: PhotoChoice) -> some View {
        let on = picked == photo.url
        let current = photo.url == item.imageURL
        return Button {
            picked = photo.url
            Haptics.tap()
        } label: {
            Color.white
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .overlay {
                    AsyncImage(url: URL(string: photo.url), transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        case .failure:
                            Color.clear.onAppear { broken.insert(photo.url) }
                        default:
                            Theme.sunken.overlay { ProgressView().tint(Theme.muted) }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(on ? Theme.primary : Theme.border, lineWidth: on ? 4 : 2)
                }
                .overlay(alignment: .topTrailing) {
                    if on {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .black))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(Theme.primary, in: Circle())
                            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                            .padding(6)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if current {
                        Text("Now")
                            .font(.wb(.caption2, .black))
                            .foregroundStyle(Theme.text)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.white, in: Capsule())
                            .padding(6)
                    }
                }
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: on)
        }
        .buttonStyle(CardPressStyle())
        .accessibilityLabel("Photo from \(photo.source ?? "the web")\(current ? ", current photo" : "")")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func emptyState(icon: String, title: String, text: String, retry: Bool) -> some View {
        VStack(spacing: 12) {
            IconBadge(systemImage: icon, tint: Theme.skyTint, ink: Theme.skyInk, size: 64)
            Text(title)
                .font(.wb(.headline, .black))
                .foregroundStyle(Theme.text)
            Text(text)
                .font(.wb(.subheadline, .semibold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            if retry {
                Button("Try again") { Task { await load() } }
                    .buttonStyle(.chunkyWhite)
                    .frame(maxWidth: 220)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 260)
        .padding(.horizontal, 12)
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Button {
                save(picked)
            } label: {
                if saving {
                    ProgressView().tint(.white)
                } else {
                    Label("Use this photo", systemImage: "photo")
                }
            }
            .buttonStyle(.chunky)
            .disabled(picked == nil || picked == item.imageURL || saving)

            if item.imageURL != nil {
                Button("Use the gift icon instead") { save(nil) }
                    .font(.wb(.body, .heavy))
                    .foregroundStyle(Theme.muted)
                    .frame(minHeight: 44)
                    .disabled(saving)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Theme.background.overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 2) })
    }

    private func load() async {
        phase = .loading
        do {
            let photos = try await store.api.photos(url: item.url, title: item.title).photos
            // Keep the current photo in view so it's clear what's being replaced.
            var all = photos
            if let now = item.imageURL, !all.contains(where: { $0.url == now }) {
                all.insert(PhotoChoice(url: now, source: nil), at: 0)
            }
            phase = .loaded(all)
        } catch {
            phase = .failed((error as? LocalizedError)?.errorDescription ?? "Check your connection and try again.")
        }
    }

    private func save(_ url: String?) {
        saving = true
        Task {
            do {
                try await store.setPhoto(url, itemID: item.id, in: listID)
                Haptics.success()
                store.show(url == nil ? "Photo removed" : "Photo updated", .success)
                dismiss()
            } catch {
                store.show(error)
            }
            saving = false
        }
    }
}
