import Foundation

/// Only presentation preferences live in defaults. Never store titles, queries,
/// selected IDs or filesystem paths, or allow UI settings to bypass confirmation.
struct Preferences: Codable, Equatable {
    enum Theme: String, Codable { case system, light, dark }
    enum Scope: String, Codable { case all, active, archive }
    var theme: Theme = .system
    var initialScope: Scope = .all
    var showFolders = true
    var showSizes = true
    var compact = false
    var language: AppLanguage = .en

    private static let key = "LibraryPreferences.v1"

    static func read(from defaults: UserDefaults = .standard) -> Preferences {
        guard let data = defaults.data(forKey: key),
              let saved = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return saved
    }

    func store(in defaults: UserDefaults = .standard) throws {
        defaults.set(try JSONEncoder().encode(self), forKey: Self.key)
    }
}

// Keep the v1 defaults key. Preferences written by 1.3.0 have no language
// field. An unknown locale must not discard the user's other settings.
extension Preferences {
    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        theme = try fields.decode(Theme.self, forKey: .theme)
        initialScope = try fields.decode(Scope.self, forKey: .initialScope)
        showFolders = try fields.decode(Bool.self, forKey: .showFolders)
        showSizes = try fields.decode(Bool.self, forKey: .showSizes)
        compact = try fields.decode(Bool.self, forKey: .compact)
        language = (try? fields.decode(AppLanguage.self, forKey: .language)) ?? .en
    }
}
