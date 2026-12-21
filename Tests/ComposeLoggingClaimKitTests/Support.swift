import Testing
import Foundation
@testable import ComposeLoggingClaimKit

let checker = LoggingClaimChecker()

/// A question that puts a turn on Compose logging.
let loggingQuestion = "How do I set up logging for a service in Docker Compose?"

func verdict(_ answer: String, context: String = loggingQuestion) -> LoggingReport.Verdict {
    checker.check(answer, context: context).verdict
}

func kinds(_ answer: String, context: String = loggingQuestion) -> [LoggingClaim.Kind] {
    checker.claims(in: answer, context: context).map(\.kind)
}

func problems(_ yaml: String) -> [LoggingProblem] {
    LoggingFileReader.problems(AnswerBlock(kind: .code(info: "yaml"), lines: yaml.components(separatedBy: "\n")))
}

/// Answer sets written by an agent that saw only the fact sheet (`Scripts/oracle/FACTS.md`), never the code.
enum Blind {
    struct Item: Decodable {
        let id: String
        let kind: String
        let question: String
        let answer: String
    }

    static func load(_ name: String) throws -> [Item] {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Blind") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([Item].self, from: Data(contentsOf: url))
    }

    static func report(_ item: Item) -> LoggingReport {
        checker.check(item.answer, context: item.question)
    }
}

/// The oracle's recorded cases (`Scripts/oracle/logging.json`).
enum Oracle {
    struct File: Decodable {
        let compose: String
        let engine: String
        let daemonDefault: String
        let cases: [String: Case]
    }

    struct Case: Decodable {
        let file: String
        let config: Step?
        let create: Step?
        let inspect: Inspect?
        let logs: Logs?
        let attached: Attached?
    }

    struct Step: Decodable {
        let exit: Int
        let error: String
    }

    struct Inspect: Decodable {
        let id: String
        let log: LogConfig
    }

    struct LogConfig: Decodable {
        // swiftlint:disable identifier_name
        let `Type`: String
        let Config: [String: String]
        // swiftlint:enable identifier_name
    }

    struct Logs: Decodable {
        let docker: Read
        let compose: Read
    }

    struct Read: Decodable {
        let exit: Int
        let lines: Int
    }

    struct Attached: Decodable {
        let stdout: String
    }

    struct Changed: Decodable {
        let before: Inspect
        let restart: After
        let up: After
        let logsAfterDown: Read
    }

    struct After: Decodable {
        let exit: Int
        let after: Inspect
    }

    static func url() throws -> URL {
        guard let url = Bundle.module.url(forResource: "logging", withExtension: "json", subdirectory: "Oracle") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return url
    }

    static func load() throws -> [String: Case] {
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url()))
        #expect(file.compose == "2.32.4")
        #expect(file.engine == "27.4.0")
        #expect(file.daemonDefault == "json-file")
        return file.cases
    }

    static func changed() throws -> Changed {
        struct Only: Decodable {
            let cases: [String: Changed?]
        }
        let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: url())) as? [String: Any]
        let cases = raw?["cases"] as? [String: Any]
        let data = try JSONSerialization.data(withJSONObject: cases?["changedLogging"] ?? [:])
        return try JSONDecoder().decode(Changed.self, from: data)
    }
}
