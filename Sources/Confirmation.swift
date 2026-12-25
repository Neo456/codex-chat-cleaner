import AppKit

/// Builds a preview only. The caller still owns all validation, user
/// confirmation, running-app checks and execution.
enum DeletionConfirmation {
    static func make(_ selected: [Chat], language: AppLanguage) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = language.deleteTitle(selected.count)
        alert.informativeText = language.deleteWarning(selected.count)
        let cancel = alert.addButton(withTitle: language.text("Cancel", "Отмена"))
        let confirm = alert.addButton(withTitle: language.text("Delete Permanently", "Удалить навсегда"))
        confirm.hasDestructiveAction = true
        confirm.keyEquivalent = ""
        cancel.keyEquivalent = "\r"
        let width: CGFloat = 396
        let panel = NSScrollView(frame: NSRect(x: 0, y: 0, width: width, height: CGFloat(min(212, 16 + selected.count * 54))))
        panel.hasVerticalScroller = true
        panel.autohidesScrollers = true
        panel.borderType = .bezelBorder
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: width - 18, height: panel.contentSize.height))
        text.isEditable = false
        text.isSelectable = true
        text.textContainerInset = NSSize(width: 8, height: 7)
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.textContainer?.widthTracksTextView = true
        text.textContainer?.lineFragmentPadding = 0
        let lines = NSMutableAttributedString()
        for (index, chat) in selected.enumerated() {
            if index > 0 { lines.append(NSAttributedString(string: "\n\n")) }
            let folder = chat.folder.isEmpty ? language.noFolder : URL(fileURLWithPath: chat.folder).lastPathComponent
            lines.append(NSAttributedString(string: (chat.title.isEmpty ? language.untitled : chat.title) + "\n",
                attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.labelColor]))
            let context = language.sections[chat.archived ? 2 : 1] + " · " + oneLine(folder) + " · " + String(chat.id.suffix(12))
            lines.append(NSAttributedString(string: context,
                attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor]))
        }
        text.textStorage?.setAttributedString(lines)
        panel.documentView = text
        text.sizeToFit()
        text.scrollToBeginningOfDocument(nil)
        alert.accessoryView = panel
        return alert
    }
}
