import Testing
@testable import ComposeLoggingClaimKit

/// The `logging:` blocks of compose files an answer shows.
struct FileTests {
    static func service(_ logging: String) -> String {
        "services:\n  api:\n    image: myorg/api:2.3\n    logging:\n" + logging
    }

    @Test func eachMeasuredRefusalIsFound() {
        #expect(problems(Self.service("      driver: syslog\n      options:\n        max-size: \"10m\"\n"))
            == [.optionNotForDriver(option: "max-size", driver: "syslog")])
        #expect(problems(Self.service("      options:\n        max_size: \"10m\"\n")) == [.misspelledOption("max_size")])
        #expect(problems(Self.service("      driver: local\n      options:\n        max_file: \"3\"\n"))
            == [.misspelledOption("max_file")])
        #expect(problems(Self.service("      options:\n        max-size: \"10m\"\n        max-file: \"3\"\n"
                                      + "        compress: true\n"))
            == [.booleanValue(option: "compress", value: "true")])
        #expect(problems(Self.service("      driver: json-file\n      options:\n        max-size: 10Mi\n"))
            == [.kubernetesSuffix("10Mi")])
        #expect(problems(Self.service("      options:\n        max-size: \"1 Gi\"\n")) == [.kubernetesSuffix("1 Gi")])
        #expect(problems(Self.service("      options:\n        max-size: \"10m\"\n        max-file: \"0\"\n"))
            == [.maxFileBelowOne("0")])
        #expect(problems(Self.service("      options:\n        max-size: \"10m\"\n        compress: \"true\"\n"))
            == [.compressWithoutFiles])
        #expect(problems(Self.service("      options:\n        max-file: \"1\"\n        compress: \"1\"\n"))
            == [.compressWithoutFiles])
        #expect(problems(Self.service("      driver: gelf\n")) == [.gelfWithoutAddress])
        #expect(problems(Self.service("      options:\n        mode: nonblocking\n")) == [.invalidMode("nonblocking")])
        #expect(problems(Self.service("      driver: json-file\n      driver_opts:\n        max-size: \"10m\"\n"))
            == [.driverOptsKey])
        #expect(problems("logging:\n  driver: json-file\nservices:\n  api:\n    image: x\n") == [.topLevelLogging])
    }

    @Test func acceptedFilesHaveNoProblems() {
        for logging in ["      driver: json-file\n      options:\n        max-size: \"10m\"\n        max-file: 3\n"
                            + "        compress: \"true\"\n",
                        "      driver: local\n      options:\n        max-size: 10MiB\n",
                        "      driver: none\n      options:\n        max-size: \"10m\"\n",
                        "      driver: gelf\n      options:\n        gelf-address: \"udp://graylog:12201\"\n",
                        "      driver: fluentd\n      options:\n        fluentd-async: \"true\"\n",
                        "      driver: loki\n      options:\n        loki-url: \"http://loki:3100\"\n",
                        "      options:\n        mode: non-blocking\n        max-buffer-size: \"4m\"\n",
                        "      driver: syslog\n      options:\n        compress: \"false\"\n        mode: 'blocking'\n"] {
            let found = problems(Self.service(logging))
            let remote = logging.contains("syslog") && logging.contains("compress")
            #expect(found.isEmpty != remote, "\(logging): \(found)")
        }
        #expect(problems("services:\n  api:\n    image: x\n").isEmpty)
        #expect(problems("x: 1\n").isEmpty)
    }

    @Test func anchorsAreFilledIn() {
        let shared = """
        x-logging: &default-logging
          driver: syslog
          options:
            max-size: "10m"
        services:
          api:
            image: x
            logging: *default-logging
          web:
            image: y
            logging: *unknown
        """
        #expect(problems(shared) == [.optionNotForDriver(option: "max-size", driver: "syslog")])
        let fine = "x-logging: &l\n  driver: json-file\nx-other: 1\nservices:\n  api:\n    image: x\n    logging: *l\n"
        #expect(problems(fine).isEmpty)
    }

    @Test func linesTheReaderSkips() {
        let file = "services:\n\n  # comment\n  api:\n    - list\n    logging:\n      driver: gelf # gelf\n"
        #expect(problems(file) == [.gelfWithoutAddress])
        #expect(LoggingFileReader.unquoted("'x'") == "x")
        #expect(LoggingFileReader.unquoted("'x\"") == "'x\"")
        #expect(LoggingFileReader.unquoted("x") == "x")
        #expect(LoggingFileReader.pair("x-y.z: 1")?.0 == "x-y.z")
        #expect(LoggingFileReader.pair(": 1") == nil)
        #expect(LoggingFileReader.pair("a:b") == nil)
    }

    @Test func wordingNamesTheCode() {
        let all: [LoggingProblem] = [.optionNotForDriver(option: "max-size", driver: "gelf"), .misspelledOption("max_size"),
                                     .booleanValue(option: "compress", value: "true"), .kubernetesSuffix("10Mi"),
                                     .maxFileBelowOne("0"), .compressWithoutFiles, .gelfWithoutAddress,
                                     .invalidMode("x"), .driverOptsKey, .topLevelLogging]
        for problem in all {
            #expect(!problem.description.isEmpty)
            #expect(!Wording.problem(problem).isEmpty)
            #expect(checker.judge(LoggingClaim(kind: .fileProblem(problem), sentence: "x")).severity == .wrong)
        }
        #expect(Wording.problem(.misspelledOption("max_file")).contains("`max-file`"))
    }

    @Test func aFileBehindAWarningIsNotJudged() {
        let file = "```yaml\n" + Self.service("      driver: gelf\n") + "```"
        #expect(kinds("This is the broken file:\n" + file).isEmpty)
        #expect(kinds("Use this:\n" + file) == [.fileProblem(.gelfWithoutAddress)])
    }
}
