import AppKit
import ReclaimCore
import SwiftUI

/// The result of an update check: still checking, up to date, failed, or a new release with its notes.
struct UpdateSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.title3.weight(.semibold))
                    Text("You have Reclaim \(AppModel.currentVersion).").foregroundStyle(.secondary)
                }
            }
            content
        }
        .padding(24)
        .frame(width: 500)
    }

    private var title: String {
        switch model.updateState {
        case .available(let release): "Reclaim \(release.version) is available"
        case .upToDate: "Reclaim is up to date"
        case .failed: "Couldn't check for updates"
        case .idle, .checking: "Checking for updates…"
        }
    }

    @ViewBuilder private var content: some View {
        switch model.updateState {
        case .available(let release):
            available(release)
        case .failed(let message):
            Text(message).foregroundStyle(.secondary).textSelection(.enabled)
            buttons {
                Button("Try Again") { model.checkForUpdates(userInitiated: true) }
                Button("OK") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        case .upToDate:
            buttons {
                Button("OK") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        case .idle, .checking:
            ProgressView().controlSize(.small)
            buttons {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
    }

    private func available(_ release: ReleaseInfo) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if !release.notes.isEmpty {
                ScrollView {
                    ReleaseNotes(markdown: release.notes)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .frame(maxHeight: 260)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Or update from Terminal, with no Gatekeeper warning:")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack {
                    Text(installCommand)
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button(copied ? "Copied" : "Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(installCommand, forType: .string)
                        copied = true
                    }
                    .controlSize(.small)
                }
            }
            if release.notes.isEmpty {
                Link("See what's new on GitHub", destination: release.pageURL)
            }
            buttons {
                Button("Skip This Version") { model.skip(release) }
                Spacer()
                Button("Later") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Download") {
                    NSWorkspace.shared.open(release.downloadURL ?? release.pageURL)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private let installCommand = "curl -fsSL https://reclaim.mostofa.me/install.sh | sh"

    private func buttons<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack {
            Spacer()
            content()
        }
    }
}

/// GitHub release notes, which are Markdown: headings, bullets and inline formatting.
private struct ReleaseNotes: View {
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(markdown.components(separatedBy: .newlines).enumerated()), id: \.offset) { _, raw in
                line(raw.trimmingCharacters(in: .whitespaces))
            }
        }
    }

    @ViewBuilder private func line(_ text: String) -> some View {
        if text.isEmpty {
            Spacer().frame(height: 4)
        } else if text.hasPrefix("#") {
            inline(String(text.drop { $0 == "#" }).trimmingCharacters(in: .whitespaces))
                .font(.headline)
                .padding(.top, 4)
        } else if text.hasPrefix("- ") || text.hasPrefix("* ") {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•")
                inline(String(text.dropFirst(2)))
            }
        } else {
            inline(text)
        }
    }

    private func inline(_ text: String) -> Text {
        let attributed = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
        return Text(attributed)
    }
}

/// A quiet notice at the foot of the sidebar while a newer version is waiting.
struct UpdateNotice: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let release = model.availableUpdate {
            Button {
                model.showUpdateSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Reclaim \(release.version) is available").font(.callout.weight(.medium))
                        Text("See what's new").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(10)
                .background(.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(10)
        }
    }
}
