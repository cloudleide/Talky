# Contributing to Talky

Thanks for helping. Bug reports, fixes and small, focused features are all welcome. For a larger change, open an issue first so we can agree on the shape before you write it.

By contributing you agree that your work is licensed under the [Apache License 2.0](LICENSE), like the rest of Talky. Everyone taking part follows the [Code of Conduct](CODE_OF_CONDUCT.md). Security problems go through [SECURITY.md](SECURITY.md), not through issues.

## Reporting a problem

Use the bug report form. Name the Talky version, the system, the model and, for paste or learning problems, the app you dictated into. Never attach private speech or transcripts.

## Building and testing

**Mac app** (Apple silicon, macOS 14 or newer, Xcode Command Line Tools):

```sh
make test                          # builds, then runs the built-in checks
open .build.noindex/Talky.app
```

**Windows and Linux edition** (Rust, and on Linux the ALSA headers from `libasound2-dev`):

```sh
cd cross
cargo test                         # the shared logic, also runs on a Mac
./package.sh                       # tests, builds and packages on Linux, or on Windows in Git Bash
```

[docs/MAINTAINING.md](docs/MAINTAINING.md) describes the layout of the source, what the build pins and how a release is made.

## What a good change looks like

- **One thing per pull request.** Mention work you noticed on the way instead of doing it in the same change.
- **Keep both editions in step.** `cross/src/format.rs` and `cross/src/lexicon.rs` are ports of `Format.swift` and `Lexicon.swift` and share their test cases. Change both sides together, or say why one side does not apply.
- **Add a check for what you changed.** The Mac app checks itself in `Sources/Talky/main.swift`, the Rust crate with `#[cfg(test)]` modules next to the code. Tests must not write preferences or settings files, because the built app shares them with the installed one.
- **Stay local.** Talky does not send speech, text or usage data anywhere. A change that adds a network request needs a very good reason and a switch.
- **Pin what the build downloads.** Runtimes and models are checked against a SHA-256 digest. GitHub Actions are pinned to a commit.
- **Match the code around you.** Short files, plain names, comments that say why. Code and comments are in English.
- **Write interface text in both languages.** German is written in the source. Add the English to `Resources/en.lproj/Localizable.strings` for the Mac app and to the table in `cross/src/words.rs` for the tray edition, with the German text as the key.
- **Describe what you tested by hand.** The automated checks cannot see the menu, the permissions dialogs or whether another app took the paste. The lists in `docs/MAINTAINING.md` show what to try.

## Pull requests

1. Fork, branch from `main` and make your change.
2. Run `make test` or `cargo test` for the side you touched.
3. Open the pull request and fill in the template. The build runs on macOS, Windows and Linux and has to pass.
4. User-visible changes get a line in the notes of the next release under `docs/releases/`. A maintainer adds the version.

Write commit and pull request titles as a sentence that says what changes for the user, such as "Keep Escape from the app in front while recording".
