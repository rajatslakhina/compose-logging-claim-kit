import Testing
@testable import ComposeLoggingClaimKit

/// How sentences are read: pronouns, conditions, quotes, instructions, history, lists and headings.
struct ReaderTests {
    @Test func aShortReplyAnswersTheQuestion() {
        #expect(kinds("Yes, it is refused.", context: "Does the `syslog` driver accept `max-size`?")
            == [.statement(.rotationOnAnyDriver, says: false)])
        #expect(kinds("No, it isn't.", context: "Is `restart: always` ignored after a manual stop? I set `max-size`.")
            .isEmpty)
        #expect(LoggingClaimReader.asksAboutLogging("Is `512` fine for `max-size`?"))
        #expect(!LoggingClaimReader.asksAboutLogging(nil))
        #expect(LoggingClaimReader.asksAboutLogging(""))
    }

    @Test func pronounsPointBack() {
        #expect(kinds("The `gelf` driver ships logs to Graylog. It still works with `docker logs`.")
            == [.statement(.remoteDriversReadable, says: true)])
        #expect(kinds("Docker keeps a cache for `gelf`, and it lets `docker logs` work.")
            == [.statement(.remoteDriversReadable, says: true)])
        #expect(kinds("The `gelf` driver ships logs to Graylog. `docker logs` still works with it.").isEmpty)
    }

    @Test func conditionsTellWhatAClauseIsAbout() {
        #expect(LoggingClaimReader.splitCondition("When set, it works").1 == "When set")
        #expect(LoggingClaimReader.splitCondition("When `a,b` is set").1 == nil)
        #expect(LoggingClaimReader.splitCondition("If it is set,").1 == nil)
    }

    @Test func quotedInstructedQuestionedAndOldTextStatesNothing() {
        #expect(kinds("People say \"`docker logs` doesn't work with `gelf`\", but that is old news.").isEmpty)
        #expect(kinds("Set `max-size` and run `docker compose restart`.").isEmpty)
        #expect(kinds("To keep logs small, `max-size` works with `syslog`.").isEmpty)
        #expect(kinds("Does `docker logs` work with `gelf`?").isEmpty)
        #expect(kinds("Many people think `docker logs` doesn't work with `gelf`.").isEmpty)
        #expect(kinds("Before Docker 20.10, `docker logs` didn't work with `gelf`.").isEmpty)
        #expect(kinds("Years ago `docker logs` used to fail with the `syslog` driver.").isEmpty)
        #expect(LoggingClaimReader.unquoted("an 'odd quote") == "an 'odd quote")
        #expect(LoggingClaimReader.unquoted("it's `x` and \u{201C}y\u{201D}") == "it's `x` and ")
        #expect(LoggingClaimReader.unquoted("it\u{2019}s fine") == "it\u{2019}s fine")
        #expect(LoggingClaimReader.unquoted("the users\u{2019}") == "the users\u{2019}")
    }

    @Test func listsHeadingsAndTablesAreReadAsTheyShouldBe() {
        let answer = """
        # `docker logs` doesn't work with `gelf`
        > `docker logs` doesn't work with `gelf`
        | `docker logs` | broken with `gelf` |
        - `docker logs` still works with `gelf`.
        1. The `gelf` driver requires `gelf-address`.
        """
        #expect(kinds(answer) == [.statement(.remoteDriversReadable, says: true),
                                  .statement(.gelfNeedsAddress, says: true)])
        #expect(LoggingClaimReader.withoutMarker("12. item") == "item")
        #expect(LoggingClaimReader.withoutMarker("1.5 is fine") == "1.5 is fine")
    }

    @Test func aClaimMadeTwiceIsReadOnce() {
        let answer = "`docker logs` doesn't work with `gelf`. Again, `docker logs` doesn't work with `gelf`."
        #expect(checker.claims(in: answer, context: loggingQuestion).count == 1)
    }

    @Test func agreeingPhrasesReadAsOneAndDisagreeingOnesAsNone() {
        #expect(kinds("`docker logs` works with `gelf`, it is not empty.")
            == [.statement(.remoteDriversReadable, says: true)])
        #expect(kinds("`docker logs` works with `gelf` and is empty.").isEmpty)
        #expect(kinds("`max-file` only works with `max-size`.") == [.statement(.maxFileAloneRotates, says: false)])
    }
}
