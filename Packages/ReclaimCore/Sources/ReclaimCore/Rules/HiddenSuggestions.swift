import Foundation

/// What the user chose never to see suggested: single paths, and everything some built-in rules find.
public struct HiddenSuggestions: Sendable, Equatable {
    public var paths: Set<String>
    public var ruleIDs: Set<String>

    public init(paths: some Sequence<String> = [], ruleIDs: some Sequence<String> = []) {
        self.paths = Set(paths)
        self.ruleIDs = Set(ruleIDs)
    }

    public func contains(_ suggestion: Suggestion) -> Bool {
        paths.contains(suggestion.path) || ruleIDs.contains(suggestion.match.ruleID)
    }
}
