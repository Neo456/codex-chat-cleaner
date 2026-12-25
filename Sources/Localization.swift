import Foundation

/// Shared between AppKit and the embedded interface. Never infer the default
/// from the system locale or from the language of a user's conversations.
enum AppLanguage: String, Codable, CaseIterable {
    case en, ru

    func text(_ en: String, _ ru: String) -> String { self == .ru ? ru : en }
    var untitled: String { text("Untitled chat", "Чат без названия") }
    var noFolder: String { text("No folder", "Без папки") }
    var sections: [String] {
        [text("All Chats", "Все чаты"), text("Active", "Активные"), text("Archive", "Архив")]
    }

    func deleteTitle(_ count: Int) -> String {
        count == 1 ? text("Delete this chat?", "Удалить этот чат?")
                   : text("Delete the selected chats?", "Удалить выбранные чаты?")
    }

    func deleteWarning(_ count: Int) -> String {
        if count == 1 {
            return text("This will permanently delete the selected chat and any child chats. You can’t undo this action.",
                        "Этот чат и все его дочерние чаты будут удалены. Восстановить переписку будет нельзя.")
        }
        return text("This will permanently delete all \(count) selected chats and any child chats. You can’t undo this action.",
                    "Будут удалены отмеченные чаты (\(count)) и связанные с ними дочерние чаты. Восстановить переписку будет нельзя.")
    }
}

/// Catalog results may be on screen across a language switch. Keep both
/// variants for generated notices only. User titles, paths and text stay raw.
struct LocalizedText: Encodable, Equatable {
    let en: String
    let ru: String
    init(_ en: String, _ ru: String) { self.en = en; self.ru = ru }
    func value(in language: AppLanguage) -> String { language.text(en, ru) }
}

struct AppError: LocalizedError {
    let copy: LocalizedText
    init(_ en: String, _ ru: String? = nil) { copy = LocalizedText(en, ru ?? en) }
    init(_ copy: LocalizedText) { self.copy = copy }
    var message: String { copy.en }
    var errorDescription: String? { message }
}

extension Error {
    func description(in language: AppLanguage) -> String {
        (self as? AppError)?.copy.value(in: language) ?? localizedDescription
    }
}
