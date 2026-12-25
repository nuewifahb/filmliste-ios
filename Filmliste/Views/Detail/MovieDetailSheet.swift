import SwiftData
import SwiftUI
import UIKit

struct MovieDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL

    @Bindable var movie: Movie

    @State private var isRefreshing = false
    @State private var copiedMagnetID: String?
    @State private var newMagnetInput = ""
    @State private var showDeleteConfirm = false

    private var settings: AppSettings { AppSettings.shared }

    var body: some View {
        NavigationStack {
            ZStack {
                CinemaTheme.ambientBackground

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        heroHeader
                        quickStatusPills
                        ratingAndReviewCard
                        streamingCard
                        magnetLinksCard
                        synopsisAndCreditsCard
                        deleteButton
                    }
                    .padding(16)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle(movie.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task { @MainActor in
                            isRefreshing = true
                            let coordinator = AutoIndexCoordinator()
                            await coordinator.refreshExistingMovie(movie, settings: settings)
                            try? modelContext.save()
                            isRefreshing = false
                            Haptics.success()
                        }
                    } label: {
                        if isRefreshing {
                            ProgressView().tint(CinemaTheme.gold)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .foregroundStyle(CinemaTheme.warmBronze)
                        }
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") {
                        try? modelContext.save()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(CinemaTheme.warmBronze)
                }
            }
        }
        .preferredColorScheme(.dark)
        .alert("Film löschen?", isPresented: $showDeleteConfirm) {
            Button("Abbrechen", role: .cancel) {}
            Button("Löschen", role: .destructive) {
                modelContext.delete(movie)
                try? modelContext.save()
                dismiss()
            }
        } message: {
            Text("«\(movie.title)» wird aus deiner lokalen Filmliste entfernt.")
        }
    }

    // MARK: - Hero Section
    private var heroHeader: some View {
        HStack(alignment: .top, spacing: 14) {
            CachedPosterView(
                urlString: movie.posterURL,
                fallbackTitle: movie.title,
                cornerRadius: 12
            )
            .frame(width: 104, height: 154)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
            )

            VStack(alignment: .leading, spacing: 6) {
                Text(movie.title)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(.white)

                Text(metaLine)
                    .font(.system(size: 13))
                    .foregroundStyle(CinemaTheme.textSecondary)

                HStack(spacing: 6) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.gold)
                    Text(String(format: "%.1f / 5", movie.displayScore))
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(.white)
                }

                if movie.imdbRating != nil || movie.tmdbRatingPercent != nil {
                    HStack(spacing: 8) {
                        if let imdb = movie.imdbRating {
                            Text(String(format: "IMDb %.1f", imdb))
                        }
                        if let tmdb = movie.tmdbRatingPercent {
                            Text("TMDB \(tmdb)%")
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(CinemaTheme.textMuted)
                }

                if !movie.director.isEmpty {
                    Text("Regie: \(movie.director)")
                        .font(.system(size: 12.5))
                        .foregroundStyle(CinemaTheme.textSecondary)
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 0)
        }
    }

    private var metaLine: String {
        var items = [String(movie.releaseYear)]
        if !movie.formattedRuntime.isEmpty { items.append(movie.formattedRuntime) }
        if !movie.genres.isEmpty { items.append(movie.genres.prefix(2).joined(separator: ", ")) }
        return items.joined(separator: " • ")
    }

    // MARK: - Quick Toggle Pills
    private var quickStatusPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                statusTogglePill(
                    title: "Watchlist",
                    icon: "bookmark.fill",
                    isActive: movie.isWatchlist
                ) {
                    movie.isWatchlist.toggle()
                    try? modelContext.save()
                }

                statusTogglePill(
                    title: "Gesehen",
                    icon: "eye.fill",
                    isActive: movie.isWatched
                ) {
                    movie.isWatched.toggle()
                    if movie.isWatched && movie.watchedDate == nil {
                        movie.watchedDate = .now
                    }
                    try? modelContext.save()
                }

                statusTogglePill(
                    title: "Favorit",
                    icon: "heart.fill",
                    isActive: movie.isFavorite
                ) {
                    movie.isFavorite.toggle()
                    try? modelContext.save()
                }

                if movie.isWatched {
                    statusTogglePill(
                        title: "Re-Watch",
                        icon: "arrow.2.squarepath",
                        isActive: movie.isRewatch
                    ) {
                        movie.isRewatch.toggle()
                        try? modelContext.save()
                    }
                }
            }
        }
    }

    private func statusTogglePill(
        title: String,
        icon: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(isActive ? CinemaTheme.gold : CinemaTheme.textSecondary)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isActive ? .white : CinemaTheme.textSecondary)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(
                Capsule(style: .continuous)
                    .fill(isActive ? Color.white.opacity(0.15) : Color.white.opacity(0.05))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(isActive ? CinemaTheme.borderHighlight : CinemaTheme.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Rating, Watched Date & Comment
    private var ratingAndReviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Meine Bewertung")
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                InteractiveStarRatingView(
                    rating: Binding(
                        get: { movie.userRating },
                        set: {
                            movie.userRating = $0
                            try? modelContext.save()
                        }
                    ),
                    starSize: 20,
                    spacing: 5
                )
            }

            if movie.isWatched {
                Divider().overlay(CinemaTheme.borderSubtle)
                DatePicker(
                    "Gesehen am",
                    selection: Binding(
                        get: { movie.watchedDate ?? .now },
                        set: {
                            movie.watchedDate = $0
                            try? modelContext.save()
                        }
                    ),
                    displayedComponents: .date
                )
                .font(.system(size: 14))
                .foregroundStyle(.white)
                .tint(CinemaTheme.warmBronze)
            }

            Divider().overlay(CinemaTheme.borderSubtle)

            VStack(alignment: .leading, spacing: 6) {
                Text("Notiz / Kommentar")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(CinemaTheme.textSecondary)

                TextField("z. B. Meisterwerk im IMAX!", text: $movie.userComment)
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .onSubmit {
                        try? modelContext.save()
                    }
            }
        }
        .padding(14)
        .cinemaCard(cornerRadius: 16)
    }

    // MARK: - Streaming Providers (CH)
    private var streamingCard: some View {
        let providers = movie.streamingProviders
        return VStack(alignment: .leading, spacing: 10) {
            Text("Verfügbare Streaming-Dienste (\(settings.watchRegion))")
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(.white)

            if providers.isEmpty {
                Text("Keine Streaming-Anbieter gespeichert. Tippe oben links auf Aktualisieren, um CH-Anbieter neu abzufragen.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(CinemaTheme.textMuted)
            } else {
                ForEach(providers) { provider in
                    HStack(spacing: 10) {
                        StreamingBadgeView(provider: provider, size: 28)
                        Text(provider.name)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer()
                        Text(provider.availabilityType.rawValue)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(CinemaTheme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.white.opacity(0.06), in: Capsule())
                    }
                }
            }
        }
        .padding(14)
        .cinemaCard(cornerRadius: 16)
    }

    // MARK: - Stored Magnet-Links (Magnet-URIs only)
    private var magnetLinksCard: some View {
        let magnets = movie.magnetLinks
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "link")
                    .foregroundStyle(CinemaTheme.warmBronze)
                Text("Magnet-Links (CH Eigengebrauch)")
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(magnets.count)")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(CinemaTheme.textSecondary)
            }

            if magnets.isEmpty {
                Text("Noch keine Magnet-Links hinterlegt.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(CinemaTheme.textMuted)
            } else {
                ForEach(magnets) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(item.quality)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(CinemaTheme.gold)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Color.white.opacity(0.08), in: Capsule())

                            if !item.sizeFormatted.isEmpty {
                                Text(item.sizeFormatted)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(CinemaTheme.textSecondary)
                            }
                            if let seeds = item.seeders {
                                Text("• \(seeds) Seeds")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(CinemaTheme.textMuted)
                            }
                            Spacer()

                            Button {
                                UIPasteboard.general.string = item.magnetURI
                                copiedMagnetID = item.id
                                Haptics.success()
                            } label: {
                                Label(
                                    copiedMagnetID == item.id ? "Kopiert" : "Kopieren",
                                    systemImage: copiedMagnetID == item.id ? "checkmark" : "doc.on.doc"
                                )
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(copiedMagnetID == item.id ? .green : CinemaTheme.warmBronze)
                            }

                            if let url = URL(string: item.magnetURI) {
                                Button {
                                    openURL(url)
                                } label: {
                                    Image(systemName: "arrow.up.forward.square")
                                        .font(.system(size: 14))
                                        .foregroundStyle(.white.opacity(0.8))
                                }
                                .padding(.leading, 4)
                            }

                            Button {
                                var current = movie.magnetLinks
                                current.removeAll { $0.id == item.id }
                                movie.magnetLinks = current
                                try? modelContext.save()
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(CinemaTheme.textMuted)
                            }
                            .padding(.leading, 4)
                        }

                        Text(item.title)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(2)
                    }
                    .padding(10)
                    .background(CinemaTheme.cardSurfaceSecondary, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
            }

            HStack(spacing: 8) {
                TextField("Magnet-Link hinzufügen (magnet:?xt=...)", text: $newMagnetInput)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(CinemaTheme.inputSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                Button("Speichern") {
                    let trimmed = newMagnetInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard trimmed.lowercased().hasPrefix("magnet:?") else { return }
                    var updated = movie.magnetLinks
                    updated.insert(
                        MagnetLinkItem(
                            title: "\(movie.title) (Manuell)",
                            magnetURI: trimmed,
                            quality: MagnetURIBuilder.detectQuality(in: trimmed),
                            sourceName: "Manuell"
                        ),
                        at: 0
                    )
                    movie.magnetLinks = updated
                    newMagnetInput = ""
                    try? modelContext.save()
                    Haptics.success()
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(CinemaTheme.ctaTop, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .disabled(!newMagnetInput.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("magnet:?"))
            }
        }
        .padding(14)
        .cinemaCard(cornerRadius: 16)
    }

    // MARK: - Synopsis & Cast
    private var synopsisAndCreditsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Beschreibung")
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(.white)

            Text(movie.overview.isEmpty ? "Keine Beschreibung gespeichert." : movie.overview)
                .font(.system(size: 13.5))
                .foregroundStyle(Color.white.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)

            if !movie.cast.isEmpty {
                Divider().overlay(CinemaTheme.borderSubtle)
                Text("Besetzung: \(movie.cast.joined(separator: ", "))")
                    .font(.system(size: 12.5))
                    .foregroundStyle(CinemaTheme.textSecondary)
            }
        }
        .padding(14)
        .cinemaCard(cornerRadius: 16)
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            showDeleteConfirm = true
        } label: {
            HStack {
                Image(systemName: "trash")
                Text("Aus Filmliste entfernen")
                    .fontWeight(.semibold)
            }
            .font(.system(size: 14))
            .foregroundStyle(.red.opacity(0.9))
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .cinemaCard(cornerRadius: 14)
        }
        .buttonStyle(.plain)
    }
}
