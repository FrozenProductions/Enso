[Enso](../README.md) / Documentation

# Enso documentation

For help using the app, start with [your first script](../README.md#write-your-first-script) or the [user guide and keyboard shortcuts](guide.md).

## Developer guides

| Task | Start here |
| --- | --- |
| Set up a Mac, run the app, or replay onboarding | [Local development](development.md) |
| Reproduce CI, run focus tests, or measure editor performance | [Testing](development.md#testing) |
| Trace a shortcut, wheel action, or editor command | [Architecture](architecture.md) |
| Find the source and tests for a feature | [Source map](architecture.md#source-map) |
| Change file handling, library order, or saved preferences | [Storage and compatibility](storage.md) |
| Publish a version or repair release downloads | [CI and releases](releases.md) |

## Where changes belong

Enso has one [executable target](../Sources/Enso/) and one [test target](../Tests/EnsoTests/). The directory names group related code within those targets. For example, a change to script reordering usually starts in [ScriptReorder.swift](../Sources/Enso/Wheel/ScriptReorder.swift) and [ScriptReorderTests.swift](../Tests/EnsoTests/Wheel/ScriptReorderTests.swift).

The app’s **Help → Enso Help** opens the [root README](../README.md). Keep first-run instructions and common fixes there. Update the [user guide](guide.md) when commands change and the relevant developer guide when a build step, stored format, or release procedure changes.
