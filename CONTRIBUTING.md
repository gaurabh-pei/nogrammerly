# Contributing

Thanks for helping make Nogrammerly better! Issues and pull requests are welcome.

## No code needed: test it in your app

The most useful thing you can do is try Nogrammerly in the apps you write in every day and [send a compatibility report](https://github.com/gaurabh-pei/nogrammerly/issues/new?template=app_compatibility.yml). It takes about two minutes, and "it works" is a useful answer. Reports go into the [compatibility list](docs/COMPATIBILITY.md), which shows which apps still need testing.

Also tell us if something nearly made you give up during setup, in the [setup feedback discussion](https://github.com/gaurabh-pei/nogrammerly/discussions/16).

## Good first contributions

Issues that are small and well described are labelled [**good first issue**](https://github.com/gaurabh-pei/nogrammerly/issues?q=is%3Aissue+is%3Aopen+label%3A%22good+first+issue%22). Bigger ones where help is welcome are labelled [**help wanted**](https://github.com/gaurabh-pei/nogrammerly/issues?q=is%3Aissue+is%3Aopen+label%3A%22help+wanted%22). Comment on an issue before you start, so two people don't do the same work.

- **Style rules.** Add phrase rules to `styleRules` in `Sources/NogrammerlyCore/WritingEngine.swift`, with a test in `Tests/NogrammerlyTests/WritingEngineTests.swift`. The rules are shared by the Mac and iPhone apps.
- **App compatibility fixes.** Cross-app reading, underlines and replacement on the Mac live in `Sources/Nogrammerly/SystemWritingAssistant.swift`.
- **Docs.** If a setup step confused you, a pull request that makes it clearer is very welcome.
- **Localization.** The rule-based checks are English-only today.

## Getting started

### Mac

```bash
./script/create_signing_identity.sh   # once: keeps the Accessibility permission across rebuilds
./script/build_and_run.sh             # build and launch dist/Nogrammerly.app
swift test                            # run the tests
swift package --allow-writing-to-package-directory format --swift-version 5.10 --paths Sources --paths Tests --paths iOS --paths Package.swift --paths script/make_artwork.swift          # auto-format
swift package --allow-writing-to-package-directory format --lint --swift-version 5.10 --paths Sources --paths Tests --paths iOS --paths Package.swift --paths script/make_artwork.swift   # lint check
```

To skip the initial bulk reformat commit in `git blame`, run `git config blame.ignoreRevsFile .git-blame-ignore-revs`.

You only need the Xcode Command Line Tools; full Xcode isn't required (note: on CLT-only Macs, SwiftLint needs `DYLD_FRAMEWORK_PATH=/Library/Developer/CommandLineTools/usr/lib` to load `sourcekitdInProc.framework` if invoked directly). AI features need macOS 26+ with Apple Intelligence turned on.

### iPhone and Windows

- iPhone and iPad: see [iOS/README.md](iOS/README.md). You need full Xcode 26+.
- Windows: see [windows/README.md](windows/README.md#build-from-source). You need Windows and .NET 10.

## Guidelines

- Keep everything on-device. Pull requests that send user text over the network won't be accepted.
- Never read secure (password) fields.
- Match the surrounding code style (formatted with `airbnb/swift`), keep changes focused, and add a test where it makes sense.
- Testing tip: run `.build/debug/Nogrammerly` from a terminal that has Accessibility access. It inherits that permission, so you don't need to re-grant it after each build.
