import Testing
@testable import ComposeLoggingClaimKit

/// The demo's conversation, checked the way the demo checks it.
struct ConversationTests {
    let question = "Our VM's disk filled up with container logs overnight. We run `docker compose up -d` on one host "
        + "and send the `api` logs to Graylog with the `gelf` driver. How do we cap the logs in `compose.yaml`?"

    @Test func theFirstAnswerIsWrongFiveWays() {
        let answer = """
        Docker rotates `json-file` logs at 10 MB by default, so the disk filled because of the `gelf` driver. Since \
        you use `gelf`, `docker logs` won't work for that container anymore.

        Add rotation options to the service:

        ```yaml
        services:
          api:
            logging:
              driver: gelf
              options:
                gelf-address: "udp://graylog:12201"
                max-size: "10m"
                max-file: "3"
        ```

        Then run `docker compose restart` to apply the new log settings.
        """
        let report = checker.check(answer, context: question)
        #expect(report.verdict == .wrong)
        #expect(report.findings.map(\.claim.kind) == [
            .statement(.defaultRotates, says: true),
            .statement(.remoteDriversReadable, says: false),
            .fileProblem(.optionNotForDriver(option: "max-file", driver: "gelf")),
            .fileProblem(.optionNotForDriver(option: "max-size", driver: "gelf")),
            .statement(.restartAppliesLogging, says: true)
        ])
        #expect(report.corrections.count == 5)
    }

    @Test func theFollowUpIsWrongTwoWays() {
        let followUp = "Do the option values have to be quoted? And could we put one `logging:` block at the top?"
        let answer = "Yes, log option values must be quoted strings, so write `max-file: \"3\"`. A top-level "
            + "`logging:` block applies to every service, so you only write it once."
        #expect(kinds(answer, context: followUp) == [.statement(.bareNumbersAccepted, says: false),
                                                     .statement(.topLevelLoggingAccepted, says: true)])
    }
}
