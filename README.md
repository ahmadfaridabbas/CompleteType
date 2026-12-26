# CompleteType

A native Mac menu bar app that suggests your next words as you type, in most apps. The AI model runs **on your Mac**: no account, no word limit, and nothing you type is sent anywhere.

**[Website](https://ahmadfaridabbas.com/CompleteType/)** · **[Download](https://github.com/ahmadfaridabbas/CompleteType/releases/latest)** · macOS 14+ · Apple silicon

![CompleteType: finish your sentences, one word at a time](docs/assets/og-image.png)

## Use

| Key | What it does |
| --- | --- |
| **Tab** | Accepts the next word |
| **Shift-Tab** | Accepts the whole suggestion (you can swap these) |
| **Esc** | Dismisses it |

## Features

- Suggestions appear in grey at your cursor, usually in under a fifth of a second on an M4 Mac.
- Finishes half-typed words as well as sentences.
- Shows nothing when the model isn't confident. You choose how picky it is.
- A small glyph above your text is bright when a suggestion is ready.
- The menu shows how many words it has completed, in total and today.
- Optional context: a note about you and your style, and copied text (off by default).
- Optional learning from the suggestions you accept (off by default, with a button to erase it).
- Turn it off everywhere or per app. Terminals and common password managers start off.
- Works with other models in GGUF format.

**Limits:** it only suggests at the end of a line, and only in apps that share their text through macOS accessibility features.

## Install

1. Download `CompleteType-1.2.6.dmg` from [Releases](https://github.com/ahmadfaridabbas/CompleteType/releases/latest), open it and drag CompleteType to Applications.
2. Open it. This build is **not Apple-notarized**, so macOS will say it can't verify the developer. Click **Done**, then **Open Anyway** in **System Settings → Privacy & Security**.
3. Click **Allow** in CompleteType's window, then:
   - **macOS 27.3 or later:** under **System & App Protection Override**, click **+**, choose CompleteType under **Recently Requested**, choose **Override System Protections**, and confirm.
   - **Earlier versions:** turn on CompleteType in the list.
4. Click **Download** to get the AI model (Gemma 4 E2B, 2.84 GB, once).

### Updates

CompleteType checks GitHub for a new version once a day. You can turn this off in Settings. It installs an update only when you click **Update**, then closes and reopens. Copies older than 1.2 need to be replaced by hand once, and macOS may ask for permission again.

Before replacing itself, the app checks that every file in the update is intact, that it is signed with CompleteType's own release certificate, and that it is the version announced. If any check fails, nothing is changed. The certificate is self-made rather than issued by Apple. It shows that an update comes from the same developer as the copy you have, but can't vouch for your first download. The code is in [`Update.swift`](Sources/CompleteTypeCore/Update.swift).

Before replacing itself, the app checks that every file in the update is intact, that it is signed with CompleteType's own release certificate, and that it is the version announced. If any check fails, nothing is changed. The certificate is self-made rather than issued by Apple. It shows that an update comes from the same developer as the copy you have, but can't vouch for your first download. The code is in [`Update.swift`](Sources/CompleteTypeCore/Update.swift).

## Privacy

- **Reads** the text field you are typing in. Password fields are skipped.
- **Keeps** your settings, a count of completed words, and a system log of events and timings, never text.
- **Learns** only if you turn it on. It then saves the suggestions you accept, each with up to four words before it, in `~/Library/Application Support/CompleteType/Learned.json`. The file is not encrypted by the app, is readable only by your user account and is left out of Time Machine backups. Text with email addresses, links, long codes or four or more digits is skipped, but other private text could be saved. **Erase** in Settings deletes it all.
- **Goes online** to download the model from Hugging Face when you click Download, and to check GitHub for new versions and download the ones you choose to install. None of these requests include anything you type.

The permission it needs is broad: it could let an app read and control everything on your Mac. CompleteType uses it to read the current text field, notice Tab and Esc, and type what you accept. The relevant code is in [`TextReader.swift`](Sources/CompleteType/TextReader.swift) and [`KeyTap.swift`](Sources/CompleteType/KeyTap.swift).

## Build from source

Needs Xcode with Swift 5.10 or later and Apple silicon. The first build downloads the [llama.cpp](https://github.com/ggml-org/llama.cpp) framework (78 MB) and checks its SHA-256.

```sh
make            # build CompleteType.app
make install    # also copy it to /Applications
make test       # run the tests
make dmg        # build the disk image and checksum in dist/
```

Try a model from the command line:

```sh
swift run -c release ct-bench /path/to/model.gguf
```

## Project layout

```
Sources/CompleteTypeCore/  Model engine, text logic, model downloader
Sources/CompleteType/      The app: text reading, overlay, keys, settings
Sources/ct-bench/          Command-line model test
Tests/                     Unit tests
Packaging/                 App metadata, icon drawing, licenses
docs/                      Website (GitHub Pages)
```

See [PUBLISHING.md](PUBLISHING.md) for releases and the website, and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for third-party licenses.

## License

CompleteType is released under the [MIT License](LICENSE). © 2026 Ahmad Farid Abbas.
