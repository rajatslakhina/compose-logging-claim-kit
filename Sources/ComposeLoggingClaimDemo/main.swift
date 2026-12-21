import ComposeLoggingClaimKit
import Foundation

/// `ComposeLoggingClaimDemo --set answers.json` prints each item's verdict and findings (for answer sets written
/// blind); with no arguments it runs the demo scenario.
let arguments = CommandLine.arguments
if arguments.count == 3, arguments[1] == "--set" {
    struct Item: Decodable {
        let id: String
        let kind: String
        let question: String
        let answer: String
    }
    let data = try Data(contentsOf: URL(fileURLWithPath: arguments[2]))
    let checker = LoggingClaimChecker()
    for item in try JSONDecoder().decode([Item].self, from: data) {
        let report = checker.check(item.answer, context: item.question)
        print("\(item.id) \(item.kind) \(report.verdict.rawValue)")
        for finding in report.findings {
            print("    \(finding.severity) \(describe(finding.claim.kind)) <- \(finding.claim.sentence.prefix(150))")
        }
    }
    exit(0)
}

func describe(_ kind: LoggingClaim.Kind) -> String {
    switch kind {
    case let .statement(fact, says): "\(fact.rawValue), stated \(says)"
    case let .fileProblem(problem): "compose file: \(problem)"
    }
}

func show(_ title: String, _ text: String, context: String) {
    let report = checker.check(text, context: context)
    print("\(title): \(report.summary)")
    for finding in report.findings {
        print("  \(finding.severity == .holds ? "ok   " : "WRONG") \(describe(finding.claim.kind))")
    }
    for correction in report.corrections {
        print("    -> \(correction)")
    }
    print("")
}

let checker = LoggingClaimChecker()
print("ComposeLoggingClaimKit demo: what an answer says about Docker Compose logging")
print("")
for (title, text) in answers { show(title, text, context: question) }
for (title, text) in followUpAnswers { show(title, text, context: followUp) }

let ledger = LoggingLedger()
_ = await ledger.review(answers[0].text, context: question)
let repeated = await ledger.review("One more thing: `docker compose restart` applies the new log settings.",
                                   context: "Thanks, anything else?")
let stats = await ledger.statistics
print("Ledger: \(stats.reviews) reviews, \(stats.claims) claims, \(stats.flagged) flagged, \(stats.repeated) repeated "
      + "(the second turn: \(repeated.summary))")
