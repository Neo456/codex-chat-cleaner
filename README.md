<p align="center">
  <img src="ui/brand.svg" width="82" height="82" alt="">
</p>

<h1 align="center">Codex Chat Cleaner</h1>

<p align="center">
  Find old Codex chats on your Mac, read them, and delete the ones you no longer need.
</p>

<p align="center">
  <a href="https://github.com/Neo456/codex-chat-cleaner/releases/download/v1.4.0/CodexChatCleaner-1.4.0-arm64.dmg"><strong>Download for Mac ↓</strong></a>
  &nbsp; · &nbsp; <a href="#quick-start">Quick start</a>
  &nbsp; · &nbsp; <a href="#before-you-delete">Before you delete</a>
  &nbsp; · &nbsp; <a href="#build-from-source">Build from source</a>
</p>

<p align="center">
  <a href="https://github.com/Neo456/codex-chat-cleaner/releases/tag/v1.4.0">v1.4.0</a> &nbsp; · &nbsp; macOS 14+ &nbsp; · &nbsp; Apple Silicon &nbsp; · &nbsp; English / Русский &nbsp; · &nbsp; <a href="LICENSE">MIT</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="screenshots/chats-dark.png">
  <img src="screenshots/chats.png" alt="All Chats on macOS, with two Studio conversations selected and their combined file size shown before deletion." width="100%">
</picture>

## Quick start

1. Download the [DMG](https://github.com/Neo456/codex-chat-cleaner/releases/download/v1.4.0/CodexChatCleaner-1.4.0-arm64.dmg) and drag **CodexChatCleaner** into **Applications**. A [ZIP and checksums](https://github.com/Neo456/codex-chat-cleaner/releases/tag/v1.4.0) are also available.
2. Open **All Chats**. Press <kbd>⌘</kbd> <kbd>F</kbd> to search by title or ID, or pick a project under **All folders**.
3. Choose **Largest first** to see which sessions take up the most space. Click a title to read the conversation. Press <kbd>Esc</kbd> to return to the same spot in the list.

The download is signed locally and has no Apple notarization. macOS may block the first launch. You can also [build it yourself](#build-from-source).

## A closer look

| [Read a conversation](screenshots/reader.png) | [Set up the app](screenshots/settings.png) |
|:---:|:---:|
| [![Conversation viewer in dark mode](screenshots/reader.png)](screenshots/reader.png) | [![Settings with English selected](screenshots/settings.png)](screenshots/settings.png) |
| Step through results with ← and →. Use **Open in Codex** to pick up where you left off. | Choose a starting section, compact rows or a theme. **General → Language** switches between English and Russian. |

English is the default. Changing the language keeps your filters, selection and original message text. The screenshots use fictional chats.

## Before you delete

> [!WARNING]
> Deletion is permanent and can include child chats. Back up any history you need to keep. **Select all** includes every eligible result, even rows outside the window.

1. Check individual chats and review the count and total size at the bottom. Changing a filter clears checkmarks on chats it hides.
2. Quit **ChatGPT** and **Codex** with <kbd>⌘</kbd> <kbd>Q</kbd>. You can leave both apps running while browsing.
3. Click **Delete…** and review each title, folder, archive status and short ID. **Cancel** is the default. Choose **Delete Permanently** only when the list is right.

The app checks the selected files again before calling the Codex command bundled with ChatGPT or Codex in Applications. A lock marks a chat that cannot be safely identified for deletion. Open it to see the reason and use **Show in Finder** to inspect its files. If a batch stops partway through, refresh with <kbd>⌘</kbd> <kbd>R</kbd> and review what remains.

## What appears in the list?

The app reads local Codex history under `~/.codex` or an absolute `CODEX_HOME` path. It reads active and archived sessions in `.jsonl` and `.jsonl.zst` files and uses local SQLite indexes when available. ChatGPT cloud conversations are outside this list.

<details>
<summary><strong>File sizes, large sessions and local data</strong></summary>

- The total is the size of the selected session files. Actual disk space recovered can differ.
- When reading a file directly, the viewer skips lines over 64 MiB. In-memory decompression is limited to 256 MiB.
- After deletion, the app updates the local sidebar cache. Check **About** for warnings if an entry still appears.
- The interface is bundled with the app. Browsing works offline. **Open in Codex** and **Open in ChatGPT** hand the selected link to the corresponding app or browser.

</details>

<details>
<summary><strong>Open a saved transcript</strong></summary>

Choose **Open File…** and select a JSON file smaller than 20 MB in the format below. For a permanent sidebar shortcut, put `This-Chat.json` next to the app and refresh. Imported conversations open read-only.

```json
{
  "format": "codex-chat-cleaner-transcript",
  "title": "Release notes",
  "messages": [
    {"author": "user", "text": "Which shortcut opens search?"},
    {"author": "assistant", "text": "Press ⌘F."}
  ]
}
```

</details>

## Keyboard shortcuts

| Keys | Action |
| --- | --- |
| ⌘1 · ⌘2 · ⌘3 | All Chats · Active · Archive |
| ⌘F | Search by title or ID |
| ↑ ↓ · Space · Return | Move through the list, check a row, open a chat |
| ← → | Read the previous or next result |
| Esc | Return to the list, clear search or clear selection |
| ⌘R · ⌘O | Refresh the list or open a transcript |
| ⌘, · ⌘/ | Settings or Keyboard Shortcuts |

## Build from source

On an Apple Silicon Mac with macOS 14 or later and Xcode Command Line Tools installed, run

```sh
git clone https://github.com/Neo456/codex-chat-cleaner.git
cd codex-chat-cleaner
bash build.sh ./build
```

Open `build/CodexChatCleaner.app`. If that file exists, choose another output folder. The build uses Swift, AppKit and WebKit. It includes local copies of [React 18.3.1](vendor/React-LICENSE.txt) and [Zstandard 1.5.7](vendor/Zstd-LICENSE.txt).

See [Development and tests](CONTRIBUTING.md) for the project layout and the commands to run against temporary data.

## License

[MIT](LICENSE) © 2026 Neo456. React and Zstandard retain their own [license notices](vendor).

Independent macOS utility. This project is unaffiliated with OpenAI.
