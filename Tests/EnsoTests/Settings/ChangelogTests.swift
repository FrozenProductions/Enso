import Foundation
import Testing

@testable import Enso

@Test func changelogShowsPublishedStableReleases() throws {
    let data = Data(#"""
        [
          {"id":3,"tag_name":"v1.2","draft":true,"prerelease":false},
          {"id":2,"tag_name":"v1.2-beta","draft":false,"prerelease":true},
          {"id":1,"tag_name":"v1.1","draft":false,"prerelease":false,"published_at":"2026-12-18T10:00:00Z",
           "body":"## Changes\r\n\r\n- **Automatic** updates\r\n* Read `notes`"}
        ]
        """#.utf8)
    let releases = try ChangelogRelease.published(in: data)
    #expect(releases.map(\.tagName) == ["v1.1"])
    let release = try #require(releases.first)
    #expect(release.publishedAt != nil)
    #expect(String(release.notes.characters) == "Changes\n\n• Automatic updates\n• Read notes")
}

@Test func changelogHandlesMissingNotes() throws {
    let data = Data(#"[{"id":1,"tag_name":"v1.0","draft":false,"prerelease":false,"body":null}]"#.utf8)
    let release = try #require(ChangelogRelease.published(in: data).first)
    #expect(String(release.notes.characters) == "No release notes were provided.")
}
