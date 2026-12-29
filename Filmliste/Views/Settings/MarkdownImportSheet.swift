import SwiftData
import SwiftUI
import UIKit

/// Pre-import Markdown checklist review sheet with live parsing, exact 0.5-step rating preview,
/// and per-entry Auto / Movie / Series override toggles for ambiguous titles.
struct MarkdownImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let onCompleted: (MarkdownImportReport) -> Void

    @State private var markdownText: String = ""
    @State private var typeOverrides: [String: PreferredImportMediaType] = [:]
    @State private var isImporting: Bool = false
    @State private var progressCurrent: Int = 0
    @State private var progressTotal: Int = 0

    private let placeholderExample = """
    - [ ] Thor: Ragnarok
    - [ ] Limitless
    - [x] Dune: Part Two 8.5/10 war gut
    - [x] Fight Club 8/10 könnte kürzer sein
    """

    private var parsedEntries: [ParsedMarkdownEntry] {
        let base = BackupAndMarkdownService.parseMarkdown(markdownText)
        return base.map { entry in
            var copy = entry
            if let override = typeOverrides[entry.id] {
                copy.preferredType = override
            }
            return copy
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(L10n.markdownImport)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.textSecondary)

                            Spacer()

                            Button {
                                if let clip = UIPasteboard.general.string, !clip.isEmpty {
                                    Haptics.light()
                                    markdownText = clip
                                }
                            } label: {
                                Label(L10n.paste, systemImage: "doc.on.clipboard")
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(AppTheme.accent)
                        }

                        ZStack(alignment: .topLeading) {
                            if markdownText.isEmpty {
                                Text(placeholderExample)
                                    .font(.subheadline.monospaced())
                                    .foregroundStyle(AppTheme.textTertiary)
                                    .padding(12)
                            }

                            TextEditor(text: $markdownText)
                                .scrollContentBackground(.hidden)
                                .font(.subheadline.monospaced())
                                .foregroundStyle(AppTheme.textPrimary)
                                .frame(minHeight: 180)
                                .padding(8)
                        }
                        .background(
                            AppTheme.surface,
                            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                        )
                    }

                    // Live Parsed Preview with Auto / Film / Serie Toggle
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(L10n.detectedEntries)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.textSecondary)
                            Spacer()
                            Text("\(parsedEntries.count)")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(parsedEntries.isEmpty ? AppTheme.textTertiary : AppTheme.accent)
                        }

                        if parsedEntries.isEmpty {
                            Text(L10n.markdownFooter)
                                .font(.caption)
                                .foregroundStyle(AppTheme.textSecondary)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    AppTheme.surface,
                                    in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                                )
                        } else {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(L10n.importTypeHint)
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.textTertiary)

                                ForEach(parsedEntries.prefix(20)) { entry in
                                    HStack(spacing: 8) {
                                        Image(systemName: entry.isWatched ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(entry.isWatched ? AppTheme.accent : AppTheme.textTertiary)

                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(entry.title)
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(AppTheme.textPrimary)
                                                .lineLimit(1)

                                            if !entry.userComment.isEmpty {
                                                Text(entry.userComment)
                                                    .font(.caption2)
                                                    .foregroundStyle(AppTheme.textSecondary)
                                                    .lineLimit(1)
                                            }
                                        }

                                        Spacer(minLength: 4)

                                        if let rating = entry.userRating {
                                            PersonalRatingBadge(rating: rating, compact: true)
                                        }

                                        Button {
                                            Haptics.selection()
                                            typeOverrides[entry.id] = entry.preferredType.next
                                        } label: {
                                            Text(entry.preferredType.localizedShortLabel)
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(entry.preferredType == .auto ? AppTheme.textSecondary : Color.black)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 3.5)
                                                .background(
                                                    entry.preferredType == .auto ? AppTheme.surfaceElevated : AppTheme.accent,
                                                    in: Capsule(style: .continuous)
                                                )
                                                .lineLimit(1)
                                                .fixedSize(horizontal: true, vertical: false)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                if parsedEntries.count > 20 {
                                    Text("+\(parsedEntries.count - 20)")
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(AppTheme.textSecondary)
                                }
                            }
                            .padding(12)
                            .background(
                                AppTheme.surface,
                                in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                            )
                        }
                    }

                    if isImporting {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                ProgressView()
                                    .controlSize(.small)
                                Text(L10n.importingProgress)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                Spacer()
                                if progressTotal > 0 {
                                    Text("\(progressCurrent)/\(progressTotal)")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(AppTheme.textSecondary)
                                }
                            }

                            if progressTotal > 0 {
                                ProgressView(
                                    value: Double(progressCurrent),
                                    total: Double(max(1, progressTotal))
                                )
                                .tint(AppTheme.accent)
                            }
                        }
                        .padding(12)
                        .background(
                            AppTheme.surface,
                            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                        )
                    }
                }
                .padding(16)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle(L10n.importChecklistTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.cancel) {
                        dismiss()
                    }
                    .disabled(isImporting)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await runImport() }
                    } label: {
                        Text(L10n.importButton)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .disabled(parsedEntries.isEmpty || isImporting)
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(AppTheme.accent)
    }

    private func runImport() async {
        let entries = parsedEntries
        isImporting = true
        progressCurrent = 0
        progressTotal = entries.count

        let report = await BackupAndMarkdownService.importMarkdownEntries(
            entries,
            into: modelContext,
            onProgress: { current, total in
                Task { @MainActor in
                    progressCurrent = current
                    progressTotal = total
                }
            }
        )

        isImporting = false
        onCompleted(report)
        dismiss()
    }
}
