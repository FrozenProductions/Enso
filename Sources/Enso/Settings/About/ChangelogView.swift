import Luminare
import SwiftUI

struct ChangelogRelease: Decodable, Identifiable {
    let id: Int
    let tagName: String
    let publishedAt: Date?
    let body: String?
    let draft: Bool
    let prerelease: Bool

    static func published(in data: Data) throws -> [Self] {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Self].self, from: data).filter { !$0.draft && !$0.prerelease }
    }

    var notes: AttributedString {
        guard let text = body?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return AttributedString("No release notes were provided.")
        }
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        var result = AttributedString()
        for line in lines {
            if !result.characters.isEmpty { result += AttributedString("\n") }
            let heading = line.prefix(while: { $0 == "#" })
            let isHeading = !heading.isEmpty && line.dropFirst(heading.count).first == " "
            let isBullet = line.hasPrefix("- ") || line.hasPrefix("* ")
            let prefixLength = isHeading ? heading.count + 1 : (isBullet ? 2 : 0)
            let content = String(line.dropFirst(prefixLength))
            var formatted = (try? AttributedString(markdown: content, options: .init(interpretedSyntax: .inlineOnly)))
                ?? AttributedString(content)
            if isHeading { formatted.font = .headline }
            if isBullet { result += AttributedString("• ") }
            result += formatted
        }
        return result
    }
}

struct ChangelogView: View {
    @Binding var isPresented: Bool
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var preferences = Preferences.shared
    private let installedVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    @State private var releases: [ChangelogRelease] = []
    @State private var page = 1
    @State private var hasMore = false
    @State private var isLoading = true
    @State private var failure: String?
    @State private var attempt = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 40, height: 40)
                    .accessibilityHidden(true)
                Text("Changelog").font(.system(size: 20, weight: .semibold, design: .rounded))
                Spacer()
                action("Done") { isPresented = false }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            Divider()
            if releases.isEmpty {
                status.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 14) {
                        ForEach(releases) { release in
                            releaseSection(release)
                        }
                        status
                    }
                    .padding(16)
                }
            }
        }
        .frame(width: 520, height: 430)
        .background {
            let backdrop = (colorScheme == .dark ? Color.black : Color.white).opacity(preferences.glassDimming)
            EnsoGlass(shape: RoundedRectangle(cornerRadius: 24), clearBackdrop: backdrop)
        }
        .onExitCommand { isPresented = false }
        .task(id: attempt) { await loadPage() }
    }

    private func releaseSection(_ release: ChangelogRelease) -> some View {
        let version = release.tagName.trimmingPrefix("v")
        return LuminareSection {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text("Enso \(version)").font(.title3.weight(.semibold))
                    if let installedVersion, version == installedVersion {
                        Text("Installed")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.tint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.tint.opacity(0.12), in: Capsule())
                    }
                    Spacer()
                    if let date = release.publishedAt {
                        Text(date, style: .date).font(.callout).foregroundStyle(.secondary)
                    }
                }
                Divider()
                Text(release.notes)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .padding(14)
        }
    }

    @ViewBuilder private var status: some View {
        if isLoading {
            ProgressView("Loading releases…").controlSize(.small)
        } else if let failure {
            ContentUnavailableView {
                Label("Couldn’t load releases", systemImage: "wifi.exclamationmark")
            } description: {
                Text(failure)
            } actions: {
                action("Try Again") { attempt += 1 }
            }
        } else if hasMore {
            action("Load Earlier Releases") { attempt += 1 }
        } else if releases.isEmpty {
            ContentUnavailableView("No releases yet", systemImage: "clock")
        }
    }

    private func action(_ title: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title).padding(.horizontal, 14)
        }
        .buttonStyle(.luminare(tinted: true))
        .luminareMinHeight(26)
        .luminareRoundingBehavior(top: true, bottom: true)
        .fixedSize()
        .padding(2)
        .settingsCapsule()
    }

    private func loadPage() async {
        isLoading = true
        failure = nil
        defer { isLoading = false }
        do {
            guard let url = URL(string: "https://api.github.com/repos/FrozenProductions/Enso/releases?page=\(page)") else {
                throw URLError(.badURL)
            }
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw URLError(.badServerResponse)
            }
            let entries = try ChangelogRelease.published(in: data)
            let existing = Set(releases.map(\.id))
            releases += entries.filter { !existing.contains($0.id) }
            hasMore = http.value(forHTTPHeaderField: "Link")?.contains("rel=\"next\"") == true
            page += 1
        } catch {
            if !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}
