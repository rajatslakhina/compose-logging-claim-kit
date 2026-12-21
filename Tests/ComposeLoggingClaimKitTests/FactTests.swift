import Testing
@testable import ComposeLoggingClaimKit

/// Each fact read from a sentence that states it, both ways round.
struct FactTests {
    static let cases: [(String, LoggingFact, Bool)] = [
        ("By default Docker uses the `json-file` logging driver.", .defaultIsJsonFile, true),
        ("By default the logging driver is `local`.", .defaultIsJsonFile, false),
        ("By default, `json-file` logs grow without limit.", .defaultRotates, false),
        ("Docker rotates `json-file` logs at 10 MB by default.", .defaultRotates, true),
        ("If you leave out the driver, the options apply to the default driver.", .optionsWithoutDriverApply, true),
        ("Options without a driver are ignored.", .optionsWithoutDriverApply, false),
        ("`max-file: 3` without quotes is accepted.", .bareNumbersAccepted, true),
        ("Log option values must be quoted strings.", .bareNumbersAccepted, false),
        ("An unquoted `compress: true` is refused.", .booleansAccepted, false),
        ("Unquoted booleans like `compress: true` work fine.", .booleansAccepted, true),
        ("`docker compose config` won't catch a misspelled log option.", .configChecksOptions, false),
        ("`docker compose config` catches a misspelled log option like `max_size`.", .configChecksOptions, true),
        ("The `syslog` driver refuses `max-size`.", .rotationOnAnyDriver, false),
        ("`max-size` works with any driver, including `gelf`.", .rotationOnAnyDriver, true),
        ("A typo such as `max_size` is refused when the container is created.", .unknownOptionsIgnored, false),
        ("Docker silently ignores unknown options.", .unknownOptionsIgnored, true),
        ("`max-size: 10Mi` fails with an invalid suffix error.", .kubernetesSuffixAccepted, false),
        ("`10Mi` works for `max-size`.", .kubernetesSuffixAccepted, true),
        ("`max-file` has no effect without `max-size`.", .maxFileAloneRotates, false),
        ("Setting `max-file: 3` alone keeps only three files.", .maxFileAloneRotates, true),
        ("`compress` needs `max-file` of at least 2.", .compressNeedsFiles, true),
        ("`compress: \"true\"` works with the default `max-file` of 1.", .compressNeedsFiles, false),
        ("Older log lines are gone once rotation discards them.", .rotatedLinesKept, false),
        ("Older lines rotated out are still available through `docker logs`.", .rotatedLinesKept, true),
        ("`docker logs` still works with the `gelf` driver thanks to dual logging.", .remoteDriversReadable, true),
        ("`docker logs` doesn't work with `syslog`.", .remoteDriversReadable, false),
        ("With `cache-disabled: \"true\"`, `docker logs` refuses to read the container.",
         .cacheDisabledStopsReading, true),
        ("`cache-disabled` has no effect on `docker logs`.", .cacheDisabledStopsReading, false),
        ("With `driver: none`, `docker logs` returns nothing.", .noneReadable, false),
        ("`docker logs` still shows output with the none driver.", .noneReadable, true),
        ("Even with `driver: none`, an attached `docker compose up` still prints the output.",
         .attachedShowsNone, true),
        ("With `driver: none`, `docker compose up` shows nothing in the terminal.", .attachedShowsNone, false),
        ("If the fluentd server is unreachable, the container does not start.", .fluentdNeedsServer, true),
        ("The container starts anyway when fluentd is down.", .fluentdNeedsServer, false),
        ("With `fluentd-async: \"true\"`, the container starts even without a fluentd server.",
         .fluentdAsyncStarts, true),
        ("`fluentd-async` doesn't help.", .fluentdAsyncStarts, false),
        ("The `gelf` driver requires `gelf-address`.", .gelfNeedsAddress, true),
        ("`gelf-address` is optional for the gelf driver.", .gelfNeedsAddress, false),
        ("The Loki driver is a plugin you install with `docker plugin install`.", .pluginDriversBuiltIn, false),
        ("Loki is built in, so the driver works out of the box.", .pluginDriversBuiltIn, true),
        ("A top-level `logging:` block is refused.", .topLevelLoggingAccepted, false),
        ("A `logging:` block at the top of the file applies to every service.", .topLevelLoggingAccepted, true),
        ("An `x-logging` anchor shared by the services works.", .anchorWorks, true),
        ("YAML anchors in `x-logging` are ignored by Compose.", .anchorWorks, false),
        ("`driver_opts` is refused under `logging:`.", .driverOptsAccepted, false),
        ("Under `logging:`, `driver_opts` is where the driver settings go.", .driverOptsAccepted, true),
        ("`docker compose restart` keeps the old log settings.", .restartAppliesLogging, false),
        ("After changing `max-size`, `docker compose restart` applies the new settings.",
         .restartAppliesLogging, true),
        ("`docker compose up -d` recreates the container with the new logging settings.", .upRecreates, true),
        ("`docker compose up -d` ignores a changed `logging:` block.", .upRecreates, false),
        ("After `docker compose down`, the logs are gone.", .logsSurviveDown, false),
        ("The logs survive `docker compose down`.", .logsSurviveDown, true),
        ("`mode: non-blocking` is accepted with `max-buffer-size`.", .nonBlockingAccepted, true),
        ("The `non-blocking` mode is not supported by json-file.", .nonBlockingAccepted, false)
    ]

    @Test(arguments: cases)
    func readsTheFact(sentence: String, fact: LoggingFact, says: Bool) {
        #expect(kinds(sentence) == [.statement(fact, says: says)], "\(sentence)")
        #expect(verdict(sentence) == (fact.truth == says ? .verified : .wrong))
    }

    @Test func everyFactHasASentenceBothWays() {
        let covered = Set(Self.cases.map(\.1))
        #expect(covered.count == LoggingFact.allCases.count)
        #expect(LoggingFact.allCases.count == 27)
        for fact in LoggingFact.allCases {
            #expect(Set(Self.cases.filter { $0.1 == fact }.map(\.2)).count == 2, "\(fact)")
            #expect(!Wording.fact(fact).isEmpty)
        }
    }
}
