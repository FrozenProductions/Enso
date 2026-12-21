[Documentation](README.md) / Releases

# CI and releases

[CI and release](../.github/workflows/ci.yml) tests revisions, packages the macOS app, and publishes two assets together. The README download uses `Enso-macOS-arm64.zip`. Sparkle reads [appcast.xml](https://github.com/FrozenProductions/Enso/releases/latest/download/appcast.xml) from the latest GitHub Release.

## What triggers the workflow

| Event | Result |
| --- | --- |
| Branch push touching a `.swift` file | Runs the test suite for the pushed revisions on macOS 26. A docs-only branch push skips it. |
| New version tag | Tests the tagged revision, validates the tag format, builds the app, and publishes a release. |
| Manual dispatch on a tag with `replace_assets` enabled | Rebuilds and replaces downloads on an existing release. |

## Prepare a release

1. Choose a version higher than the published one. The workflow accepts two or three numeric components with an optional leading `v`, such as `v1.5` or `v1.5.1`. It validates the format. Check the version increase yourself.
2. Commit a nonempty `ReleaseNotes/<tag>.md` with that exact tag spelling. See [v1.4](../ReleaseNotes/v1.4.md) for an example. If the file is absent or empty, CI asks GitHub to generate the notes.
3. Run the [test suite](development.md#testing), including [manual checks](development.md#manual-checks-by-change) for window changes. Rehearse the bundle build locally with the proposed numeric version. These commands rebuild the local bundle without publishing.

```sh
make build VERSION=1.5 SWIFT_FLAGS=--force-resolved-versions
codesign --verify --deep --strict Enso.app
plutil -p Enso.app/Contents/Info.plist
```

Check that `CFBundleShortVersionString` and `CFBundleVersion` both match the numeric version. Make applies the override to the bundled plist. The source [Info.plist](../Resources/Info.plist) supplies the version for builds without an override.

## Publish and verify

Pushing a new tag starts publication. After reviewing the intended commit and notes, substitute the actual tag in this example.

```sh
git log -1 --oneline
git tag v1.5
git push origin refs/tags/v1.5
```

Watch [Actions](https://github.com/FrozenProductions/Enso/actions/workflows/ci.yml) through the release job. Check the [latest release](https://github.com/FrozenProductions/Enso/releases/latest) for the expected version, notes, ZIP, and feed. Verify that the feed’s download URL points to the ZIP under the new tag. From an older release with the updater (v1.1 or later), use **Settings → About → Check for Updates…** to confirm the offered version and notes.

### Signing and compatibility

The Makefile ad hoc signs the app. The release job separately uses Sparkle’s `generate_appcast` with the Actions secret `SPARKLE_PRIVATE_KEY`. That key must match `SUPublicEDKey` in the plist. The project’s recorded Keychain account is `FrozenProductions.Enso`. Confirm the key location with the release maintainer before relying on it for recovery. Keep a secure backup and restrict release-tag access.

The [feed template](../Scripts/appcast-template.xml) supplies the legacy identifier `local.newui.Orbit`. Sparkle adds `frozenproductions.enso`. The workflow uses `grep` to check for both identifiers, signature fields, a description, and the expected asset URL. The separate `codesign` step checks the app bundle.

At update time, the [bundled settings](../Resources/Info.plist) require Sparkle to check the signed feed and bundle identifier and verify the download before extraction. Preserve both identifiers for clients migrating from Orbit.

## Diagnose a release

**The changelog and update prompt differ.** [ChangelogView](../Sources/Enso/Settings/About/ChangelogView.swift) reads published, stable releases from the GitHub API. The update prompt uses notes embedded in the signed feed at build time. Editing GitHub release text alone changes only the former.

**Updates are unavailable locally.** [AppUpdater](../Sources/Enso/App/AppUpdater.swift) starts only in a non-debug app bundle. Test with a release bundle. Users on versions that predate the updater need a manual download.

**Published assets need replacement.** For a packaging rerun, dispatch the workflow against the existing tag with `replace_assets` enabled. For example, `gh workflow run ci.yml --ref v1.4 -f replace_assets=true` targets v1.4. Use this only when you intend to overwrite the published ZIP and feed.

The workflow checks the tag’s commit before replacing both assets. It leaves the GitHub release body unchanged and uses the workflow and sources at that tag. The tag must already contain the replacement workflow. For source fixes or newly committed notes, publish a higher version.
