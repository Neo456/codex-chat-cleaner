# Development and tests

Use a synthetic conversation to reproduce a bug. Please keep session files, database dumps, account details and private project paths out of issues and pull requests.

## Project layout

| Directory | Contents |
| --- | --- |
| [Sources](Sources) | Swift application, AppKit menus, WebKit bridge, session catalog, transcript reader and deletion checks |
| [ui](ui) | Local React interface, keyboard navigation, English and Russian copy |
| [Tests](Tests) | Swift regression tests, generated fixtures and browser tests |
| [vendor](vendor) | React, React DOM, the arm64 Zstandard library and third-party notices |
| [screenshots](screenshots) | English interface previews with fictional conversations |

## Build

Run `bash build.sh ./build` on an Apple Silicon Mac with macOS 14+ and Xcode Command Line Tools. The script creates and signs a new app bundle. Use an empty output folder for each build.

## Native tests

```sh
bash Tests/test.sh
bash Tests/test.sh --dialogs
```

The default suite creates temporary histories and substitutes a test command for deletion. The second command also checks the real AppKit confirmation sheets offscreen in both languages.

An optional integration test runs `bash Tests/test.sh --local-cli`. It calls the installed Codex deletion command on generated chats with random IDs in a separate temporary home. It verifies the remaining fixture files byte for byte. Keep this option out of the default suite.

## Interface tests

Install Node.js and Google Chrome. Run these commands from the repository root. The test runner uses your local Chrome executable and runs the app pages offline with a mock bridge.

```sh
npm install --no-save --package-lock=false playwright
node Tests/UI.cjs
node Tests/Languages.cjs
node Tests/Layout.cjs
```

If necessary, set `CHROME_PATH` to the Chrome executable. To test a built bundle, append `build/CodexChatCleaner.app/Contents/Resources/UI` to each Node command.

## Before submitting

- For UI changes, check English and Russian at the smallest window size and in both themes.
- Keep generated labels separate from conversation text, titles and paths.
- For deletion changes, test stale files, duplicate IDs, protected sessions, cancellation and partial failures. Keep Cancel as the default action.
- Include steps to reproduce the problem and the checks you ran. Redact personal data from screenshots.
