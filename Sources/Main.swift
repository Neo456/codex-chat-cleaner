import AppKit
import Foundation
import UniformTypeIdentifiers
import WebKit

private struct Listing: Encodable {
    let chats: [Chat]
    let snapshotAvailable: Bool
    let warnings: [LocalizedText]
    let version: String
    let changedIDs: [String]
}

@main
enum CleanerApplication {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

private final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate, WKScriptMessageHandlerWithReply {
    private let catalog = Catalog()
    private lazy var transcript = Transcript(catalog: catalog)
    private lazy var deletion = Deletion(catalog: catalog)
    private let worker = DispatchQueue(label: "codex-chat-cleaner.history", qos: .userInitiated)
    private var window: NSWindow!
    private var browser: WKWebView!
    private var page: URL!
    private var deleting = false
    private var snapshot: Snapshot?
    private var language: AppLanguage = .en

    private var includedSnapshot: URL {
        Bundle.main.url(forResource: "This-Chat", withExtension: "json")
            ?? Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("This-Chat.json")
    }

    private func appearance(_ theme: Preferences.Theme) {
        switch theme {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    private func provide(_ settings: Preferences, to controller: WKUserContentController) {
        controller.removeAllUserScripts()
        if let data = try? JSONEncoder().encode(settings), let json = String(data:data, encoding:.utf8) {
            let code = "window.cleanerPreferences = Object.freeze(\(json));"
            controller.addUserScript(
                WKUserScript(source: code, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settings = Preferences.read()
        language = settings.language
        appearance(settings.theme)
        let canvas = NSColor.textBackgroundColor
        configureMenu()
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "history")
        provide(settings, to: configuration.userContentController)
        browser = WKWebView(frame: .zero, configuration: configuration)
        browser.underPageBackgroundColor = canvas
        browser.navigationDelegate = self
        browser.allowsBackForwardNavigationGestures = false

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 696),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentMinSize = NSSize(width: 710, height: 500)
        window.title = "Codex Chat Cleaner"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = canvas
        window.delegate = self
        window.contentView = browser
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("LibraryWindow")
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        guard let resources = Bundle.main.resourceURL else { return }
        let directory = resources.appendingPathComponent("UI")
        page = directory.appendingPathComponent("index.html")
        browser.loadFileURL(page, allowingReadAccessTo: directory)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func windowShouldClose(_ sender: NSWindow) -> Bool { !deleting }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if deleting {
            NSSound.beep()
            return .terminateCancel
        }
        return .terminateNow
    }

    private func configureMenu() {
        let t = language.text
        let bar = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "Codex Chat Cleaner")
        appMenu.addItem(withTitle: t("About Codex Chat Cleaner", "О программе"), action: #selector(aboutFromMenu), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: t("Settings…", "Настройки…"), action: #selector(settingsFromMenu), keyEquivalent: ",").target = self
        appMenu.addItem(withTitle: t("Keyboard Shortcuts", "Сочетания клавиш"), action: #selector(keysFromMenu), keyEquivalent: "/").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: t("Hide Codex Chat Cleaner", "Скрыть"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: t("Quit Codex Chat Cleaner", "Выйти"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        bar.addItem(appItem)

        let fileItem = NSMenuItem()
        let file = NSMenu(title: t("File", "Файл"))
        let importItem = file.addItem(withTitle: t("Open Transcript…", "Открыть файл переписки…"), action: #selector(importFromMenu),
                                      keyEquivalent: "o")
        importItem.target = self
        let refreshItem = file.addItem(withTitle: t("Refresh List", "Обновить список"), action: #selector(refreshFromMenu), keyEquivalent: "r")
        refreshItem.target = self
        file.addItem(.separator())
        file.addItem(withTitle: t("Close Window", "Закрыть окно"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileItem.submenu = file
        bar.addItem(fileItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: t("Edit", "Правка"))
        edit.addItem(withTitle: t("Cut", "Вырезать"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: t("Copy", "Копировать"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: t("Paste", "Вставить"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: t("Select All", "Выбрать всё"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        let searchItem = edit.addItem(withTitle: t("Find Chat…", "Найти чат…"), action: #selector(searchFromMenu), keyEquivalent: "f")
        searchItem.target = self
        editItem.submenu = edit
        bar.addItem(editItem)
        let viewItem = NSMenuItem()
        let viewMenu = NSMenu(title: t("View", "Вид"))
        for (index, label) in language.sections.enumerated() {
            let entry = viewMenu.addItem(withTitle: label, action: #selector(scopeFromMenu(_:)), keyEquivalent: String(index + 1))
            entry.tag = index
            entry.target = self
        }
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: t("Minimize", "Свернуть"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        viewItem.submenu = viewMenu
        bar.addItem(viewItem)
        NSApp.mainMenu = bar
    }

    private func navigate(_ page: String) {
        guard !deleting, window.attachedSheet == nil else { return }
        browser.evaluateJavaScript("window.dispatchEvent(new CustomEvent('navigate', {detail:'\(page)'}))")
    }

    @objc private func aboutFromMenu() { navigate("about") }
    @objc private func settingsFromMenu() { navigate("settings") }
    @objc private func keysFromMenu() { navigate("shortcuts") }
    @objc private func scopeFromMenu(_ sender: NSMenuItem) {
        let scopes = ["all", "active", "archive"]
        if scopes.indices.contains(sender.tag) { navigate(scopes[sender.tag]) }
    }

    @objc private func searchFromMenu() {
        browser.evaluateJavaScript("window.dispatchEvent(new Event('find-chat'))")
    }

    @objc private func importFromMenu() {
        browser.evaluateJavaScript("window.dispatchEvent(new Event('choose-snapshot'))")
    }

    @objc private func refreshFromMenu() {
        browser.evaluateJavaScript("window.dispatchEvent(new Event('refresh-chats'))")
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let samePage = action.request.url?.standardizedFileURL == page?.standardizedFileURL
        decisionHandler(samePage && action.targetFrame?.isMainFrame == true ? .allow : .cancel)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard let page else { return }
        webView.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showLoadError(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        showLoadError(error)
    }

    private func showLoadError(_ error: Error) {
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        let alert = NSAlert(error: error)
        alert.messageText = language.text("Couldn’t load the interface. Check that the entire app is downloaded on this Mac.", "Не удалось открыть интерфейс. Проверьте, что приложение полностью скачано на Mac.")
        alert.beginSheetModal(for: window)
    }

    private typealias Reply = (Any?, String?) -> Void

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame,
              message.frameInfo.request.url?.standardizedFileURL == page?.standardizedFileURL,
              let request = message.body as? [String: Any], let method = request["method"] as? String else {
            replyHandler(nil, language.text("This request is unavailable.", "Запрос недоступен."))
            return
        }
        guard !deleting else { replyHandler(nil, language.text("Wait for deletion to finish.", "Дождитесь окончания удаления.")); return }
        switch method {
        case "preferences":
            guard let raw = request["settings"] as? [String: Any],
                  let code = raw["language"] as? String, AppLanguage(rawValue: code) != nil,
                  let data = try? JSONSerialization.data(withJSONObject: raw),
                  let settings = try? JSONDecoder().decode(Preferences.self, from: data) else {
                replyHandler(nil, language.text("Couldn’t read settings.", "Не удалось прочитать настройки."))
                return
            }
            do {
                try settings.store()
                if settings.language != language {
                    language = settings.language
                    configureMenu()
                }
                provide(settings, to: browser.configuration.userContentController)
                appearance(settings.theme)
                replyHandler(["saved": true], nil)
            } catch { replyHandler(nil, language.text("Couldn’t save settings.", "Не удалось сохранить настройки.")) }
        case "list":
            work(replyHandler) {
                self.transcript.clearCache()
                let previous = self.catalog.chats
                let chats = self.catalog.reload()
                let changed = chats.compactMap { chat -> String? in
                    guard let prior = previous[chat.id] else { return nil }
                    return prior.stamps != chat.stamps || prior.files != chat.files || prior.title != chat.title
                        || prior.archived != chat.archived || prior.folder != chat.folder ? chat.id : nil
                }
                let available = FileManager.default.fileExists(atPath: self.includedSnapshot.path)
                let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
                return try self.json(Listing(chats: chats, snapshotAvailable: available,
                                             warnings: self.catalog.warnings, version: version, changedIDs: changed))
            }
        case "history":
            work(replyHandler) { [language] in
                let chat = try self.catalog.require(self.identifier(request["id"]))
                var cursor: HistoryCursor?
                if let raw = request["cursor"] as? [String: Any] {
                    let data = try JSONSerialization.data(withJSONObject: raw)
                    cursor = try JSONDecoder().decode(HistoryCursor.self, from: data)
                }
                return try self.json(self.transcript.page(chat: chat, before: cursor, language: language))
            }
        case "delete":
            confirmDeletion(request["ids"] as? [String] ?? [], replyHandler)
        case "snapshot":
            openSnapshot(includedSnapshot, replyHandler)
        case "pickSnapshot":
            guard window.attachedSheet == nil else { replyHandler(["cancelled": true], nil); return }
            let picker = NSOpenPanel()
            picker.title = language.text("Open Transcript", "Открыть файл переписки")
            picker.allowedContentTypes = [.json]
            picker.allowsMultipleSelection = false
            picker.canChooseDirectories = false
            picker.prompt = language.text("Open", "Открыть")
            picker.beginSheetModal(for: window) { answer in
                if answer == .OK, let url = picker.url { self.openSnapshot(url, replyHandler) }
                else { replyHandler(["cancelled": true], nil) }
            }
        case "openOriginal":
            openOriginal(request["id"], replyHandler)
        case "reveal":
            worker.async {
                do {
                    let urls = try self.catalog.filesToReveal(self.identifier(request["id"]))
                    DispatchQueue.main.async {
                        NSWorkspace.shared.activateFileViewerSelecting(urls)
                        replyHandler(["count": urls.count], nil)
                    }
                } catch {
                    DispatchQueue.main.async { replyHandler(nil, error.description(in: self.language)) }
                }
            }
        default:
            replyHandler(nil, language.text("Unknown command.", "Неизвестная команда."))
        }
    }

    private func identifier(_ raw: Any?) throws -> String {
        guard let value = raw as? String, let id = UUID(uuidString: value) else {
            throw AppError("Invalid chat ID.", "Некорректный идентификатор чата.")
        }
        return id.uuidString.lowercased()
    }

    private func json<Value: Encodable>(_ value: Value) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
    }

    private func work(_ reply: @escaping Reply, perform: @escaping () throws -> Any) {
        worker.async {
            do {
                let value = try perform()
                DispatchQueue.main.async { reply(value, nil) }
            } catch {
                DispatchQueue.main.async { reply(nil, error.description(in: self.language)) }
            }
        }
    }

    private func openSnapshot(_ file: URL, _ reply: @escaping Reply) {
        work(reply) {
            let read = try Snapshot.read(file)
            self.snapshot = read
            self.transcript.clearCache()
            return try self.json(read)
        }
    }

    private func openOriginal(_ raw: Any?, _ reply: @escaping Reply) {
        worker.async {
            let link: URL?
            if let raw {
                let id = try? self.identifier(raw)
                link = id.flatMap { self.catalog.chats[$0] == nil ? nil : URL(string: "codex://threads/\($0)") }
            } else {
                link = self.snapshot?.originalURL.flatMap(URL.init(string:))
            }
            DispatchQueue.main.async {
                if let link, NSWorkspace.shared.open(link) { reply(["opened": true], nil) }
                else { reply(nil, self.language.text("Couldn’t open the original chat.", "Не удалось открыть оригинал чата.")) }
            }
        }
    }

    private func desktopRunning() -> Bool {
        NSWorkspace.shared.runningApplications.contains { application in
            guard !application.isTerminated, let id = application.bundleIdentifier?.lowercased() else { return false }
            return id == "com.openai.chatgpt" || id == "com.openai.codex"
                || (application.activationPolicy == .regular && id.hasPrefix("com.openai.codex."))
        }
    }

    private func confirmDeletion(_ ids: [String], _ reply: @escaping Reply) {
        guard !deleting, !ids.isEmpty, window.attachedSheet == nil else {
            reply(nil, language.text("Select the chats you want to delete first.", "Сначала отметьте чаты для удаления."))
            return
        }
        guard !desktopRunning() else {
            reply(nil, language.text("Quit ChatGPT and Codex with ⌘Q, then click Delete again.", "Для удаления полностью закройте ChatGPT и Codex через ⌘Q. Затем нажмите «Удалить» ещё раз."))
            return
        }
        // Reserve the entire operation, including validation and the sheet.
        deleting = true
        let finish: Reply = { value, error in
            self.deleting = false
            reply(value, error)
        }
        worker.async {
            do {
                var unique = Set<String>()
                let selected = try ids.compactMap { value -> Chat? in
                    let id = try self.identifier(value)
                    guard unique.insert(id).inserted else { return nil }
                    let chat = try self.catalog.require(id)
                    if let reason = chat.protectedReason { throw AppError(reason) }
                    return chat
                }
                DispatchQueue.main.async { self.showConfirmation(selected, finish) }
            } catch {
                DispatchQueue.main.async { finish(nil, error.description(in: self.language)) }
            }
        }
    }

    private func showConfirmation(_ selected: [Chat], _ reply: @escaping Reply) {
        let alert = DeletionConfirmation.make(selected, language: language)
        alert.beginSheetModal(for: window) { answer in
            guard answer == .alertSecondButtonReturn else { reply(["cancelled": true], nil); return }
            guard !self.desktopRunning() else { reply(nil, self.language.text("ChatGPT or Codex reopened. Quit it with ⌘Q.", "ChatGPT или Codex снова открыт. Закройте приложение через ⌘Q.")); return }
            self.work(reply) { [language = self.language] in
                self.transcript.clearCache()
                let result = try self.deletion.run(selected, language: language, desktopRunning: {
                    DispatchQueue.main.sync { self.desktopRunning() }
                }, progress: { done, count in
                    guard count > 1 else { return }
                    DispatchQueue.main.async {
                        self.browser.evaluateJavaScript("window.dispatchEvent(new CustomEvent('delete-progress', {detail:\(done)}))")
                    }
                })
                return try self.json(result)
            }
        }
    }
}
