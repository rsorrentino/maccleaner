/// `auto` rules are deleted without asking; `ask` rules wait for approval.
public enum Treatment: Sendable { case auto, ask }

/// `gentle` is the daily clean, `strong` is used when space is low.
public enum Level: Sendable { case gentle, strong }

public enum AgeRule: Sendable, Equatable { case any, untouched, inTrash }

public enum Action: Sendable, Equatable {
    case command(tool: String, arguments: [String])
    case deleteChildren(root: String, age: AgeRule, excluding: [String])
    case delete(path: String)
}

/// One kind of clutter. All paths are relative to the home folder.
public struct Rule: Sendable, Identifiable {
    public let id: String
    public let title: String
    public let explanation: String
    public let treatment: Treatment
    /// Folders whose size is shown as the upper bound of what a tool command frees.
    public let sizePaths: [String]
    public let gentle: [Action]
    public let strong: [Action]

    public init(id: String, title: String, explanation: String, treatment: Treatment = .auto,
                sizePaths: [String] = [], gentle: [Action], strong: [Action]) {
        self.id = id
        self.title = title
        self.explanation = explanation
        self.treatment = treatment
        self.sizePaths = sizePaths
        self.gentle = gentle
        self.strong = strong
    }
}
