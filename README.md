<p align="center"><img src="docs/icon.png" width="128" height="128" alt="Talky icon"></p>

<h1 align="center">Talky</h1>

<p align="center">Local push-to-talk dictation for macOS, Windows and Linux.<br>Hold a key, speak, release. Nothing you say leaves your computer.</p>

<p align="center">
<a href="https://github.com/cloudleide/Talky/actions/workflows/ci.yml"><img src="https://github.com/cloudleide/Talky/actions/workflows/ci.yml/badge.svg" alt="Build"></a>
<a href="https://github.com/cloudleide/Talky/releases/latest"><img src="https://img.shields.io/github/v/release/cloudleide/Talky" alt="Latest release"></a>
<a href="LICENSE"><img src="https://img.shields.io/github/license/cloudleide/Talky" alt="License"></a>
</p>

<p align="center"><a href="https://github.com/cloudleide/Talky/releases/latest"><b>Download</b></a> · <a href="#install">Install</a> · <a href="#windows-and-linux">Windows and Linux</a> · <a href="#privacy-and-storage">Privacy</a> · <a href="CONTRIBUTING.md">Contributing</a></p>

<p align="center"><img src="docs/screenshot.png" width="860" alt="Talky on a Mac with a dictation button, transcripts grouped by day and toolbar shortcuts for the dictionary and snippets."></p>

## What it does

Hold **Fn** in a text field on an Apple silicon Mac, speak, then release. Or tap Fn twice to record hands-free and press it once to finish. Escape discards a recording, and Talky keeps that key press from the app in front, so it does not also stop what that app is doing. Talky closes the small level meter immediately and transcribes on the Mac. It pastes the result with ⌘V into the app in front and then puts back what was on the clipboard.

- **Learns your words.** A personal dictionary fixes names and technical terms. Correct a name once after dictating and Talky spells it that way from then on.
- **Snippets and styles.** Spoken snippets expand into saved text, each app can have its own writing style, and numbered lists and spoken corrections can be formatted for you.
- **Stays out of the way.** Talky lives in the menu bar, can start at login, pauses media while you dictate, inserts the last dictation again and tells you about new versions.
- **Local.** Speech recognition runs on your machine with a model you choose. There is no account and no telemetry.

The Mac app requires macOS 14 or newer. A smaller edition runs on [Windows and Linux](#windows-and-linux). The interface is in English and German and follows the language of your system. This page uses the English names. Speech recognition supports automatic language detection and manual language selection.

## Install

Choose the DMG for drag-and-drop installation or the PKG to install in /Applications. Quit earlier versions and keep a single installed copy. Download SHA256SUMS alongside the package and compare the output of `shasum -a 256 Talky-*.dmg` or `shasum -a 256 Talky-*.pkg` with its entry. Releases after 1.14.0 also carry a signed statement that GitHub built the file from this repository: `gh attestation verify Talky-*.dmg --repo cloudleide/Talky` checks it.

The public build is ad hoc signed. The installer is unsigned and the packages are not notarized. Gatekeeper may prevent opening them. Building locally is another option.

## First run

1. Open **Settings → Language & Model → Speech model** from the Talky menu. Download a model and check the **Active** label. Cohere Transcribe 2 Nano needs about 528 MB. The full model uses about 2.35 GB. Existing compatible T3 models are discovered automatically.
2. Under **Settings → Microphone & Recording**, grant microphone access. Set the Globe key action to **Do Nothing** in macOS Keyboard settings if Fn opens another feature.
3. For automatic insertion, open **Settings → Privacy** and click **Turn On** next to **Automatic pasting**. macOS controls permission to send keystrokes to other apps. This permission can allow more than paste. Talky uses it to send ⌘V, to keep Escape from the app in front while a recording runs, and to read the text field it pasted into if **Learn from corrections** is on. Restart Talky if macOS still reports access as unavailable after approval.
4. Focus an editable field, hold Fn and speak. For longer dictation, tap Fn twice and press it again when done. If the destination changed or paste is unavailable, the text is on the clipboard. Talky cannot confirm that another app accepted the paste. Use **Dictations** to recover a saved transcript.

Open **Dictations**, **Dictionary** or **Snippets** from the Talky menu bar icon. In the app, use ⌘1 through ⌘3 to switch views and ⌘, to open settings. Use ⌘F in either window to search. **Try it** in Settings lets you practice holding Fn without using the microphone.

## Dictionary and learning

Add names and terms under **Dictionary**, optionally with the spelling Talky should replace. Talky applies these rules to every dictation, fixes the casing of listed words and corrects near misses that are no ordinary German or English word. Models that support custom vocabulary also receive the list.

With **Settings → Privacy → Learn from corrections** enabled, Talky watches the field it pasted into for up to 90 seconds while that app stays in front. Fix the spelling of a name or term there, say "Rike" to "Ryke", and about two seconds after you stop typing Talky learns it. The overlay says **Learned: Ryke** with **Undo** to take it back, the menu bar offers the same for ten minutes, and **Dictionary** lists the word as learned. From the next dictation on the word is written your way.

- Only clear cases are learned without asking: a spelling fix where the old or the new word is no ordinary German or English word. A capitalised near miss between two ordinary words is suggested instead and waits under **Dictionary** until you accept or dismiss it. Replacing one ordinary lowercase word with another is rewording and is ignored.
- Choose **Ask first** under **Learn from corrections** to get every correction as a suggestion first.
- Talky finds the dictation again when you edit the text around it. A word judged while you were still typing is taken back when you finish it.
- Chromium browsers and Electron apps describe their text fields only on request. Talky asks them once it cannot read a field. Some apps and all terminals still expose nothing. For those, choose **Correct Last Dictation …** in the menu, or double-click an entry in **Dictations**. Fix the text in Talky's own window, tick the spellings to keep and save.
- Password fields are skipped and the text is held in memory only.

## Snippets, styles and formatting

- **Snippets** maps a spoken trigger to saved text, which may span several lines. Say the trigger alone or inside a sentence. Triggers match whole words, ignoring case and punctuation, and the longest trigger wins. They are matched after the dictionary has corrected the dictation, and the inserted text is never scanned again, so one snippet cannot set off another. Snippets are plain text and are never run.
- **Settings → Writing Style** lets you choose a default and a different style per app. Choose as spoken, formal, casual or all lowercase. The style follows the app the text is pasted into, identified by its bundle ID. Talky does not look at window contents for this.
- **Recognize lists and corrections** is off by default. When on, "erstens …, zweitens …" or "number one …, number two …" becomes a numbered list, "Dienstag, nein, Mittwoch" becomes "Mittwoch", and "streich das" or "scratch that" removes the last sentence. The rules are fixed, local and deliberately cautious, so some corrections stay as spoken. Leave it off for literal dictation.

## Windows and Linux

A smaller edition runs in the system tray on Windows x64 and Linux x64. It shares the model catalog and the speech runtime with the Mac app and has no settings window: everything is in the tray menu and in one settings file. The menu is in English or German. It follows the system, and **Interface** in the menu sets it by hand.

Hold **Right Ctrl**, speak, then release. Tap it twice to record hands-free and press it once to finish. A single short tap is discarded and Escape discards a recording. Talky puts the text on the clipboard, sends Ctrl+V to the window in front and then puts back the text that was on the clipboard. The tray icon is blue when idle, red while recording and amber while transcribing.

1. Download `Talky-<version>-windows-x64.zip` or `Talky-<version>-linux-x64.tar.gz` and compare it with SHA256SUMS. Unpack it anywhere and keep the files together, because the app loads its libraries from its own folder. Start `talky.exe` or `./talky`. Nothing is installed and nothing starts at login unless you set that up yourself. On Linux, `talky.desktop` is included for your application menu or autostart folder. It expects `talky` on your PATH, and a symbolic link to the unpacked file is enough.
2. Open the tray menu and choose a model under **Model**. It is downloaded, checked against the catalog and selected.
3. The menu also sets the language, the key (Right Ctrl, Right Shift, Right Alt, Pause or F9), how text is inserted, the style, and has the last ten dictations to copy again.
4. To teach Talky a spelling, correct the word where you dictated it, copy the corrected word or the whole corrected text, and choose **Learn correction from clipboard**. Talky compares the copy with the last dictation, adds the spelling to `terms` and shows what it learned at the top of the menu, with an entry to take it back. Copy a single word to teach any spelling. In a longer copy only words with a capital letter or a digit are learned, because this edition has no spell checker to tell a name from rewording.

| | Windows | Linux |
| --- | --- | --- |
| Settings | `%APPDATA%\Talky\config.json` | `~/.config/talky/config.json` |
| Models, history, log | `%LOCALAPPDATA%\Talky` | `~/.local/share/talky` |

The settings file is read again whenever it changes. Dictionary entries and snippets are edited there:

```json
"terms": [{ "word": "Talky", "heard": ["Talkie", "Torky"] }],
"snippets": [{ "trigger": "meine Signatur", "text": "Viele Grüße\nAlex" }]
```

Known limits:

- **Linux needs an X11 session.** On Wayland an app can neither watch a key in other windows nor send a paste to them, so Talky does not try. It says so in the menu, records from the menu instead and leaves the text on the clipboard. Whether the clipboard reaches Wayland apps depends on the compositor and is untested.
- The tray icon on Linux uses the StatusNotifierItem protocol. KDE, Xfce, Cinnamon and others show it. GNOME needs the AppIndicator extension. Without a tray, the key still works.
- Linux terminals paste with Ctrl+Shift+V. Choose that under **Paste** while you dictate into one.
- Windows does not let Talky paste into apps that run as administrator. The text stays on the clipboard.
- The key you hold is read, not captured, so the app in front sees it too. The offered keys do nothing on their own. On German keyboards Right Alt is Alt Gr. Escape is different: while a recording runs Talky keeps it from the app in front, so discarding a dictation does not also cancel what that app is doing.
- Only clipboard text is put back. A copied image or file is replaced by the dictation.
- The runtime uses a Vulkan GPU when the system has a working driver and the CPU otherwise. Windows needs the Microsoft Visual C++ 2015–2022 runtime, which most systems have. The Linux build is made on Ubuntu 24.04 and needs a glibc at least that new, plus ALSA.
- Not in this edition: the settings window, level meter and sounds, microphone choice and sensitivity (the system default is used), per-app styles, learning by watching the text field (use the menu command above), near-miss dictionary matches, media pause, start at login and update notices. Whisper models do not receive the dictionary as a word list.
- The packages are unsigned. Windows SmartScreen may ask before the first start.
- The `licenses` folder in each package holds the notices of the speech runtime and of every Rust crate built into the app.

## Privacy and storage

- Speech runs locally. Model downloads contact Hugging Face and are checked against the pinned file size and SHA-256 digest in [Models.json](Resources/Models.json). Models have their own licensing terms. Check each repository before use.
- Audio is kept in memory while you speak and is never written to disk. You can choose the microphone and its sensitivity under **Settings → Microphone & Recording**. Talky falls back to the system default while the chosen one is unplugged.
- A dictation is on the system clipboard until it has been pasted. Talky then restores the previous content unless **Restore the clipboard** is off or pasting was not possible. Talky marks the text as transient, but clipboard managers and Universal Clipboard may still retain or sync it. Avoid dictating secrets.
- Once a day Talky asks the GitHub API for the newest release. It sends no data about you and never installs anything itself. Turn this off under **Settings → General**.
- The dictionary, snippets, styles and usage counts (words, dictations, speaking time) are stored in local user preferences.
- The last 30 transcripts are stored by default in local user preferences. Disable history and clear existing entries separately under **Settings → Privacy**.
- Downloads live in `~/Library/Application Support/Talky/Models`. Talky also checks `~/.t3/userdata/speech/models` for compatible verified files. No T3 installation is required. Unloading frees the model session without deleting its file.

## Build from source

On an Apple silicon Mac with recent Xcode Command Line Tools, run the following from the repository root.

```sh
make test
open .build.noindex/Talky.app
```

The build downloads the pinned transcribe.cpp Metal runtime from npm using curl and checks its SHA-256 digest. No Node installation is needed. The public C header and its [MIT license](include/LICENSE) come from [transcribe.cpp v0.6.0](https://github.com/handy-computer/transcribe.cpp/tree/v0.6.0). The app bundles its license notices. No speech models ship in the app.

The Windows and Linux edition is a Rust crate in `cross/`. With Rust installed, `cross/package.sh` tests, builds and packages it on Linux, or on Windows from Git Bash. On Linux it needs the ALSA headers (`libasound2-dev`).

## Contributing

Bug reports and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to build, test and submit a change, and [docs/MAINTAINING.md](docs/MAINTAINING.md) describes the source layout and the release process. Please follow the [Code of Conduct](CODE_OF_CONDUCT.md). Report security problems privately as described in [SECURITY.md](SECURITY.md). Changes are listed in the [changelog](CHANGELOG.md).

## License

Talky is licensed under the [Apache License 2.0](LICENSE). Copyright 2026 Felix Wodlei.

The packages include third-party components under their own terms, listed in [NOTICE](NOTICE) and in the `licenses` folder of each package. Speech models are downloaded separately and have their own licenses.
