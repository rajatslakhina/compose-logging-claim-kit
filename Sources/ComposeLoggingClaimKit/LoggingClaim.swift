/// Something wrong with the `logging:` block of a compose file the answer shows, that Compose or the Engine refused.
public enum LoggingProblem: Sendable, Hashable, CustomStringConvertible {
    /// A rotation option on a driver that does not take it (`max-size` on `syslog`).
    case optionNotForDriver(option: String, driver: String)
    /// `max_size` or `max_file`: the options are spelled with a hyphen.
    case misspelledOption(String)
    /// An unquoted YAML boolean as an option value (`compress: true`).
    case booleanValue(option: String, value: String)
    /// A Kubernetes suffix in `max-size` (`10Mi`).
    case kubernetesSuffix(String)
    /// `max-file` below 1.
    case maxFileBelowOne(String)
    /// `compress: "true"` with `max-file` below 2.
    case compressWithoutFiles
    /// `gelf` without `gelf-address`.
    case gelfWithoutAddress
    /// A `mode` other than `blocking` or `non-blocking`.
    case invalidMode(String)
    /// `driver_opts:` under `logging:` (the key is `options:`).
    case driverOptsKey
    /// `logging:` at the top level of the file.
    case topLevelLogging

    /// The code the problem rests on, in a few words.
    public var description: String {
        Wording.line(self)
    }
}

/// One thing an answer says about a Compose service's logging.
public struct LoggingClaim: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        /// A general statement: it happens (`says`) or it does not.
        case statement(LoggingFact, says: Bool)
        /// The answer's own compose file has a `logging:` block Compose or the Engine refuse.
        case fileProblem(LoggingProblem)
    }

    public let kind: Kind
    /// The sentence the claim was read from, or the code line it rests on.
    public let sentence: String

    public init(kind: Kind, sentence: String) {
        self.kind = kind
        self.sentence = sentence
    }

    /// What makes a later claim the same mistake.
    var repeatKey: String {
        switch kind {
        case let .statement(fact, says): "fact:\(fact.rawValue):\(says)"
        case let .fileProblem(problem): "file:\(problem)"
        }
    }
}

/// What one claim came to.
public struct LoggingFinding: Sendable, Hashable {
    public enum Severity: Int, Sendable, Hashable, Comparable {
        case holds
        case wrong

        public static func < (lhs: Severity, rhs: Severity) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    public let claim: LoggingClaim
    public let severity: Severity
    /// What is so instead, for a wrong claim.
    public let correction: String?
    /// The same mistake was flagged earlier in the conversation.
    public internal(set) var isRepeated = false

    public init(claim: LoggingClaim, severity: Severity, correction: String?) {
        self.claim = claim
        self.severity = severity
        self.correction = correction
    }
}

/// Everything one answer's logging claims came to.
public struct LoggingReport: Sendable, Hashable {
    public enum Verdict: String, Sendable, Hashable, CaseIterable {
        /// Nothing said about logging that could be checked.
        case noClaims
        /// Every claim holds.
        case verified
        /// At least one claim is wrong.
        case wrong
    }

    public let findings: [LoggingFinding]
    public let verdict: Verdict

    public init(findings: [LoggingFinding]) {
        self.findings = findings
        verdict = switch findings.map(\.severity).max() {
        case nil: .noClaims
        case .holds?: .verified
        case .wrong?: .wrong
        }
    }

    /// The wrong findings.
    public var flagged: [LoggingFinding] {
        findings.filter { $0.severity == .wrong }
    }

    /// Flagged findings that were already flagged earlier in the conversation.
    public var repeatedCount: Int {
        flagged.filter(\.isRepeated).count
    }

    /// One sentence per flagged finding, each said once.
    public var corrections: [String] {
        var seen: Set<String> = []
        return flagged.compactMap(\.correction).filter { seen.insert($0).inserted }
    }

    public var summary: String {
        "\(verdict.rawValue): \(findings.count) claim(s), \(flagged.count) wrong"
    }
}
