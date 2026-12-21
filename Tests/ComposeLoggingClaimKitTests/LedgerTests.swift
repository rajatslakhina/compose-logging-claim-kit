import Testing
@testable import ComposeLoggingClaimKit

/// A conversation checked turn by turn.
struct LedgerTests {
    @Test func aRepeatedMistakeIsMarked() async {
        let ledger = LoggingLedger()
        let first = await ledger.review("`docker compose restart` applies the new log settings.", context: loggingQuestion)
        #expect(first.flagged.count == 1 && first.repeatedCount == 0)
        let second = await ledger.review("Again, `docker compose restart` applies the new log settings.",
                                         context: "Anything else?")
        #expect(second.flagged.count == 1 && second.repeatedCount == 1)
        #expect(second.flagged.first?.isRepeated == true)
        // A later turn not about logging keeps only a repeated mistake.
        let aside = await ledger.review("Also, `docker compose restart` applies the new log settings, and the old keys were removed.",
                                        context: "Thanks!")
        #expect(aside.findings.count == 1)
        let stats = await ledger.statistics
        #expect(stats == LoggingLedger.Statistics(reviews: 3, claims: 3, flagged: 3, repeated: 2))
    }

    @Test func forgetStartsOver() async {
        let ledger = LoggingLedger(checker: LoggingClaimChecker())
        _ = await ledger.review("`docker compose restart` applies the new log settings.", context: loggingQuestion)
        await ledger.forget()
        let again = await ledger.review("`docker compose restart` applies the new log settings.", context: loggingQuestion)
        #expect(again.repeatedCount == 0)
        let quiet = await ledger.review("Thanks.", context: "")
        #expect(quiet.verdict == .noClaims)
    }

    @Test func reportsSayWhatTheyHold() {
        let verified = checker.check("The `gelf` driver requires `gelf-address`.", context: loggingQuestion)
        #expect(verified.verdict == .verified && verified.flagged.isEmpty && verified.corrections.isEmpty)
        #expect(verified.summary == "verified: 1 claim(s), 0 wrong")
        #expect(LoggingReport(findings: []).verdict == .noClaims)
        #expect(LoggingFinding.Severity.holds < .wrong)
        let claim = LoggingClaim(kind: .statement(.upRecreates, says: true), sentence: "x")
        #expect(checker.judge(claim).severity == .holds)
        #expect(LoggingClaimReader().claims(in: "x", scene: LoggingScene()).isEmpty)
    }
}
