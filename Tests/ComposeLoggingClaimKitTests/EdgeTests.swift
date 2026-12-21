import Testing
@testable import ComposeLoggingClaimKit

/// Small cases at the edges of the reader's helpers.
struct EdgeTests {
    @Test func aLongerPhraseOfTheOtherKindWins() {
        let cue = FactCue(fact: .upRecreates, subjects: ["thing"], does: ["works"], keeps: ["only works with"])
        #expect(FactReader.says(cue, Scan(Clause("the thing only works with a flag"))) == false)
        let other = FactCue(fact: .upRecreates, subjects: ["thing"], does: ["only works with"], keeps: ["works"])
        #expect(FactReader.says(other, Scan(Clause("the thing only works with a flag"))) == true)
    }

    @Test func aBlankProseBlockBetweenFilesIsNoWarning() {
        let file = "```yaml\nservices:\n  api:\n    logging:\n      driver: gelf\n```"
        let answer = "Use this:\n" + file + "\n\n" + file.replacingOccurrences(of: "gelf", with: "syslog\n      options:\n"
                                                                                 + "        max-size: \"1m\"")
        #expect(kinds(answer) == [.fileProblem(.gelfWithoutAddress),
                                  .fileProblem(.optionNotForDriver(option: "max-size", driver: "syslog"))])
    }

    @Test func anOpenFenceStillCounts() {
        #expect(kinds("Use:\n```yaml\nservices:\n  api:\n    logging:\n      driver: gelf")
            == [.fileProblem(.gelfWithoutAddress)])
    }

    @Test func everyFactHasWording() {
        for fact in LoggingFact.allCases {
            let claim = LoggingClaim(kind: .statement(fact, says: !fact.truth), sentence: "x")
            #expect(checker.judge(claim).correction == Wording.fact(fact))
        }
    }
}
