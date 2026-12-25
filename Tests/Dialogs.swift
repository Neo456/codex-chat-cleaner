import AppKit

/// Optional AppKit checks. Create alerts offscreen, never present them and
/// never call the CLI. This test can run with ChatGPT or Codex still open.
func verifyDialogs() throws {
    _ = NSApplication.shared.setActivationPolicy(.prohibited)
    let examples = [
        Chat(id:UUID().uuidString,title:"Отчёт / Export",preview:"",folder:"/sample/Проект",updated:0,
             archived:false,bytes:1024,protectedReason:nil,files:[],stamps:[]),
        Chat(id:UUID().uuidString,title:"",preview:"",folder:"",updated:0,
             archived:true,bytes:512,protectedReason:nil,files:[],stamps:[])
    ]
    for language in AppLanguage.allCases {
        let en = language == .en
        for count in [1,2] {
            let alert = DeletionConfirmation.make(Array(examples.prefix(count)), language:language)
            alert.layout()
            let labels = en ? ["Cancel", "Delete Permanently"] : ["Отмена", "Удалить навсегда"]
            guard alert.buttons.map(\.title) == labels, alert.buttons.first?.keyEquivalent == "\r",
                  alert.buttons.first?.hasDestructiveAction == false,
                  alert.buttons.last?.hasDestructiveAction == true,
                  alert.buttons.last?.keyEquivalent == "",
                  alert.messageText == language.deleteTitle(count),
                  alert.informativeText.contains(en ? "child chats" : "дочерние чаты"),
                  let panel = alert.accessoryView as? NSScrollView, let text = panel.documentView as? NSTextView,
                  text.string.contains("Отчёт / Export"), text.string.contains("Проект"),
                  text.string.contains(en ? "Active" : "Активные"),
                  text.string.contains(String(examples[0].id.suffix(12))) else {
                throw AppError("Confirmation failed for \(language), \(count) chats")
            }
            if count == 2 {
                guard text.string.contains(en ? "Archive" : "Архив"),
                      text.string.contains(en ? "Untitled chat" : "Чат без названия"),
                      text.string.contains(en ? "No folder" : "Без папки"),
                      text.string.contains(String(examples[1].id.suffix(12))) else {
                    throw AppError("Incorrect localization of missing names in confirmation")
                }
            }
        }
        print("PASS  \(language.rawValue) AppKit confirmation for one and multiple chats, default Cancel and preserved titles")
    }
}
