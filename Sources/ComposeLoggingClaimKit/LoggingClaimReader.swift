import Foundation

/// Reads what an answer says about a Compose service's logging.
public struct LoggingClaimReader: Sendable {
    public init() {}

    public func claims(in text: String, scene: LoggingScene, context: String = "") -> [LoggingClaim] {
        guard scene.aboutLogging, !scene.pinned else { return [] }
        var claims: [LoggingClaim] = []
        var lastProse = ""
        var before = Sentences.split(context.components(separatedBy: "\n")).last
        // The answer's first clause can lean on the whole question ("Yes, it is refused.").
        var question: String? = context.trimmed.isEmpty ? nil : context
        for block in AnswerBlocks.split(text) {
            if case .code = block.kind {
                if scene.ownMarker, !Words.containsAny(Sentences.plain(lastProse), Self.warnings) {
                    claims += LoggingFileReader.problems(block).map {
                        LoggingClaim(kind: .fileProblem($0), sentence: Wording.line($0))
                    }
                }
                continue
            }
            lastProse = block.lines.last { !$0.trimmed.isEmpty } ?? ""
            for sentence in Sentences.split(Self.readable(block.lines)) {
                // "It is refused": a sentence that opens on a pronoun points back at the sentence before it, or at
                // the question for the answer's first sentence.
                defer { if sentence.split(separator: " ").count > 3 { before = sentence } }
                guard !sentence.hasSuffix("?") else { continue }
                if scene.foreign, !Words.containsAny(Sentences.plain(sentence), ["compose", "docker"]) { continue }
                claims += self.claims(sentence: sentence, before: before, question: question)
                question = nil
            }
        }
        var unique: [LoggingClaim] = []
        for claim in claims where !unique.contains(where: { $0.kind == claim.kind }) { unique.append(claim) }
        return unique
    }

    static let warnings = ["don't", "do not", "wrong", "broken", "instead of", "avoid", "won't work", "will not work",
                           "fails", "incorrect", "not like this", "breaks", "mistake", "never", "typo", "invalid",
                           "rejected", "refuses", "refused", "error", "errors", "won't start", "bad", "looks like this",
                           "probably looks like", "your current", "currently", "you probably have", "you have this",
                           "as you have it", "the broken", "the failing", "before:", "fails to start"]

    func claims(sentence: String, before: String? = nil, question: String? = nil) -> [LoggingClaim] {
        let text = Self.normalized(Self.unquoted(sentence))
        var kinds: [LoggingClaim.Kind] = []
        var previous = before.map { Self.normalized(Self.unquoted($0)) }
        var question = question
        for (raw, stated) in Self.clauses(text) {
            defer {
                previous = raw
                question = nil
            }
            // "..., and it is refused": the clause before says what "it" is.
            let pronoun = ["it ", "its ", "they ", "their ", "this ", "that ", "these ", "those "]
                .contains { raw.folded.hasPrefix($0) }
            // A short reply, or one that opens on "Yes," "No," or a pronoun, answers the question itself.
            let reply = pronoun || ["yes", "no", "nope", "yep", "correct", "right"].contains {
                raw.folded.hasPrefix($0 + ",") || raw.folded.hasPrefix($0 + " ")
            } || raw.split(separator: " ").count <= 8
            let condition = stated ?? (reply && Self.asksAboutLogging(question) ? question : nil)
                ?? (pronoun ? previous : nil)
            let scan = Scan(Clause(raw, condition: condition))
            // A goal ("To cap the log, set `max-size`") or an instruction states nothing, and neither does history
            // ("Docker used to ...").
            guard !scan.clause.isInstruction, !scan.clause.prose.hasPrefix("to "),
                  !Words.containsAny(Sentences.plain(raw + " " + (stated ?? "")), Self.history) else { continue }
            kinds += FactReader.statements(scan, condition: condition, stated: stated)
                .map { .statement($0.fact, says: $0.says) }
        }
        return kinds.map { LoggingClaim(kind: $0, sentence: sentence) }
    }

    /// Words that put a clause in the past, or in an old version.
    /// Not the bare word "older": "older log lines" are lines, not history.
    static let history = ["used to", "older docker", "older compose", "older engine", "older engines", "older releases",
                          "older release", "before compose v2", "before v2", "pre-v2", "v1 days", "v1", "back then",
                          "previously", "originally", "historically", "in the past", "earlier versions",
                          "old versions", "older versions", "compose v1", "docker-compose v1", "back in", "years ago",
                          "before docker 20.10", "before 20.10", "prior to 20.10", "until 20.10", "pre-20.10",
                          "before engine 20.10", "in docker 19", "docker 19.03", "once upon"]

    /// Whether a short reply can lean on the question: its last sentence names no code outside logging ("Is
    /// `restart: always` ignored after a manual stop?" asks about `restart`, whatever else the question set).
    static func asksAboutLogging(_ question: String?) -> Bool {
        guard let question else { return false }
        let ask = Sentences.split(question.components(separatedBy: "\n")).last ?? question
        return Sentences.codeSpans(ask).allSatisfy(loggingCode)
    }

    static let loggingMarks = ["log", "max-", "max_", "json-file", "local", "syslog", "gelf", "fluentd", "awslogs",
                               "splunk", "none", "compress", "driver", "mode", "blocking", "x-", "cache-", "options",
                               "docker compose up", "docker compose restart", "docker compose down", "up -d",
                               "restart", "down"]

    static func loggingCode(_ span: String) -> Bool {
        let code = span.lowercased()
        return loggingMarks.contains { code.contains($0) }
            || code.range(of: #"^['"]?[0-9][0-9.]*\s?[a-z]*['"]?$"#, options: .regularExpression) != nil
    }

    /// Negations that describe the setup, not the claim.
    static let rewrites = [("not just", "beyond just"), ("not only", "beyond only"), (", not ", "; not "),
                           (" rather than ", "; not "), (" instead of ", "; not "), ("no matter", "regardless of"),
                           (" while ", ", while "), ("no-op", "noop")]

    /// "Strings, numbers or null" names what is allowed; it does not say "only strings".
    static let scalars = #"\bstrings?,? (?:numbers?|integers?)(?:,? (?:or|and) (?:null|booleans?))?\b"#

    static func normalized(_ text: String) -> String {
        Sentences.pieces(text).map { piece in
            guard !piece.isCode else { return "`" + piece.text + "`" }
            let listed = piece.text.replacingOccurrences(of: scalars, with: "scalar values",
                                                         options: [.regularExpression, .caseInsensitive])
            return rewrites.reduce(listed) {
                $0.replacingOccurrences(of: $1.0, with: $1.1, options: .caseInsensitive)
            }
        }.joined()
    }

    static func clauses(_ text: String) -> [(String, String?)] {
        Sentences.clauses(text).map(splitCondition)
    }

    static let conditionStarts = ["if ", "when ", "unless ", "once ", "as long as ", "in case ", "whenever ",
                                  "with ", "without ", "for ", "after ", "since ", "on ", "under ", "in "]

    /// "If the server is down, the container does not start": the condition, and the clause after its comma.
    static func splitCondition(_ clause: String) -> (String, String?) {
        let folded = clause.folded
        guard conditionStarts.contains(where: { folded.hasPrefix($0) }) else { return (clause, nil) }
        var inCode = false
        for index in clause.indices where clause[index] == "`" || clause[index] == "," {
            if clause[index] == "`" {
                inCode.toggle()
                continue
            }
            guard !inCode else { continue }
            let rest = clause[clause.index(after: index)...].trimmed
            return rest.isEmpty ? (clause, nil) : (rest, String(clause[..<index]))
        }
        return (clause, nil)
    }
}
