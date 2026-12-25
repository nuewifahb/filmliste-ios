import SwiftUI
import UIKit

struct AutoIndexPreviewCard: View {
    let draft: IndexedMovieDraft
    let isFetchingMagnets: Bool
    let magnetIndexerConfigured: Bool
    var onAddManualMagnet: (MagnetLinkItem) -> Void
    var onOpenSettings: () -> Void

    @State private var expandOverview = false
    @State private var showingManualMagnetField = false
    @State private var manualMagnetText = ""
    @State private var copiedMagnetID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top Poster + Metadata Row
            HStack(alignment: .top, spacing: 14) {
                CachedPosterView(
                    urlString: draft.posterURL,
                    fallbackTitle: draft.title,
                    cornerRadius: 12
                )
                .frame(width: 108, height: 160)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text(draft.title)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)

                    Text(genreRuntimeLine)
                        .font(.system(size: 12.5, weight: .regular))
                        .foregroundStyle(CinemaTheme.textSecondary)
                        .lineLimit(1)

                    ratingLine

                    Text(draft.overview)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.88))
                        .lineLimit(expandOverview ? 10 : 3)
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                expandOverview.toggle()
                            }
                        }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Streaming-Anbieter gefunden:")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)

                        Text(streamingSummaryText)
                            .font(.system(size: 12.5))
                            .foregroundStyle(CinemaTheme.textSecondary)
                            .lineLimit(2)
                    }
                    .padding(.top, 2)
                }
            }

            // Magnet-Links Section (for personal use in CH, strictly Magnet-URIs)
            magnetSection

            if !castDirectorLine.isEmpty {
                Divider()
                    .overlay(CinemaTheme.borderSubtle)

                Text(castDirectorLine)
                    .font(.system(size: 12.5))
                    .foregroundStyle(CinemaTheme.textSecondary)
                    .lineLimit(2)
            }
        }
        .padding(14)
        .cinemaCard(cornerRadius: 20)
    }

    // MARK: - Subviews & Formatted Strings
    private var genreRuntimeLine: String {
        var parts = Array(draft.genres.prefix(3))
        if !draft.formattedRuntime.isEmpty {
            parts.append(draft.formattedRuntime)
        } else {
            parts.append(String(draft.releaseYear))
        }
        return parts.joined(separator: " • ")
    }

    private var ratingLine: some View {
        HStack(spacing: 4) {
            Image(systemName: "star.fill")
                .font(.system(size: 12))
                .foregroundStyle(CinemaTheme.gold)

            Text(String(format: "%.1f", draft.communityFiveStarScore))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)

            Text("/ 5")
                .font(.system(size: 12.5))
                .foregroundStyle(CinemaTheme.textSecondary)

            if let details = ratingBreakdownText {
                Text("(\(details))")
                    .font(.system(size: 12.5))
                    .foregroundStyle(CinemaTheme.textSecondary)
                    .lineLimit(1)
            }
        }
    }

    private var ratingBreakdownText: String? {
        var chunks: [String] = []
        if let imdb = draft.imdbRating {
            chunks.append(String(format: "IMDb %.1f", imdb))
        }
        if let tmdb = draft.tmdbRatingPercent {
            chunks.append("TMDB \(tmdb)%")
        }
        return chunks.isEmpty ? nil : chunks.joined(separator: " • ")
    }

    private var streamingSummaryText: String {
        guard !draft.streamingProviders.isEmpty else {
            return "Derzeit kein Streaming-Eintrag (CH)"
        }
        return draft.streamingProviders.map(\.name).joined(separator: ", ")
    }

    private var castDirectorLine: String {
        var segments: [String] = []
        if !draft.cast.isEmpty {
            segments.append(draft.cast.prefix(3).joined(separator: ", "))
        }
        if !draft.director.isEmpty {
            segments.append("Regie: \(draft.director)")
        }
        return segments.joined(separator: " • ")
    }

    @ViewBuilder
    private var magnetSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
                .overlay(CinemaTheme.borderSubtle)

            HStack {
                Image(systemName: "link")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.warmBronze)

                Text("Magnet-Links (CH)")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)

                if isFetchingMagnets {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(CinemaTheme.gold)
                } else if !draft.magnetLinks.isEmpty {
                    Text("\(draft.magnetLinks.count)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(CinemaTheme.gold, in: Capsule())
                }

                Spacer()

                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        showingManualMagnetField.toggle()
                    }
                } label: {
                    Text(showingManualMagnetField ? "Fertig" : "+ Manuell")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(CinemaTheme.warmBronze)
                }
            }

            if !draft.magnetLinks.isEmpty {
                VStack(spacing: 6) {
                    ForEach(draft.magnetLinks.prefix(3)) { item in
                        HStack(spacing: 8) {
                            Text(item.quality)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(CinemaTheme.gold)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.white.opacity(0.07), in: Capsule())

                            Text(item.title)
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.9))
                                .lineLimit(1)

                            Spacer(minLength: 4)

                            if !item.sizeFormatted.isEmpty {
                                Text(item.sizeFormatted)
                                    .font(.system(size: 11))
                                    .foregroundStyle(CinemaTheme.textMuted)
                            }

                            Button {
                                UIPasteboard.general.string = item.magnetURI
                                Haptics.success()
                                copiedMagnetID = item.id
                            } label: {
                                Image(systemName: copiedMagnetID == item.id ? "checkmark.circle.fill" : "doc.on.doc")
                                    .font(.system(size: 13))
                                    .foregroundStyle(copiedMagnetID == item.id ? .green : CinemaTheme.warmBronze)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(CinemaTheme.cardSurfaceSecondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            } else if !isFetchingMagnets {
                HStack(spacing: 6) {
                    Text(magnetIndexerConfigured
                         ? "Keine Magnet-Links für diesen Titel gefunden."
                         : "Kein Magnet-Indexer konfiguriert (Torznab / JSON).")
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.textMuted)

                    if !magnetIndexerConfigured {
                        Spacer()
                        Button("Konfigurieren") {
                            onOpenSettings()
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.warmBronze)
                    }
                }
            }

            if showingManualMagnetField {
                HStack(spacing: 8) {
                    TextField("magnet:?xt=urn:btih:...", text: $manualMagnetText)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.white)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .background(CinemaTheme.inputSurface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                    Button("OK") {
                        let clean = manualMagnetText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard clean.lowercased().hasPrefix("magnet:?") else { return }
                        let item = MagnetLinkItem(
                            title: "\(draft.title) (Manuell)",
                            magnetURI: clean,
                            quality: MagnetURIBuilder.detectQuality(in: clean),
                            sourceName: "Manuell"
                        )
                        onAddManualMagnet(item)
                        manualMagnetText = ""
                        showingManualMagnetField = false
                        Haptics.success()
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(CinemaTheme.ctaTop, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .disabled(!manualMagnetText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("magnet:?"))
                }
            }
        }
    }
}
