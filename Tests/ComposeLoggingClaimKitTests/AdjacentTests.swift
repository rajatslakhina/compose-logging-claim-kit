import Testing
@testable import ComposeLoggingClaimKit

/// Sentences about neighbouring tools and about other uses of the same words: each must read nothing.
struct AdjacentTests {
    static let quiet = [
        "`docker compose logs --tail 100 api` shows the last 100 lines.",
        "Python's logging module rotates files with RotatingFileHandler when they reach maxBytes.",
        "The deploy job logs show the container ran out of memory.",
        "Kubernetes keeps the previous container's logs, and `kubectl logs --previous` shows them.",
        "logrotate rotates /var/log/nginx/*.log daily and keeps 7 old files.",
        "Our app writes JSON logs to stdout, which Docker captures.",
        "The restart policy `unless-stopped` restarts the container after a reboot.",
        "`docker compose restart` doesn't pick up changes to the image.",
        "`docker compose up -d` recreates containers whose configuration changed.",
        "By default, `docker compose logs` prefixes each line with the service name.",
        "By default Compose names containers `project-service-1`.",
        "Docker's default bridge network isn't limited to one subnet.",
        "Environment values must be quoted strings when they look like booleans.",
        "`docker compose config` catches typos in service names.",
        "A typo in an environment variable name is silently ignored.",
        "Compose's `mem_limit` refuses `512Mi`, so check the logs for the error.",
        "By default, the app logs to syslog on the host.",
        "By default, Docker stores container logs on the local disk under /var/lib/docker/containers.",
        "Old images are removed by `docker image prune`, and the build logs are gone with them.",
        "`docker compose down` keeps your named volumes unless you pass `-v`.",
        "The healthcheck output is stored in `docker inspect` under State.Health.Log.",
        "`json-file` stores each line as a JSON object with a timestamp and the stream name.",
        "Fluent Bit forwards container logs to Elasticsearch and keeps a buffer on disk.",
        "Promtail reads the json-file logs from /var/lib/docker/containers and ships them to Loki.",
        "The `logging` package in Go writes to stderr by default.",
        "YAML anchors work for any repeated block, including `environment:`.",
        "Restarting the container clears the in-memory cache.",
        "After `docker compose down`, the network is removed too.",
        "`docker compose up` without `-d` streams every service's output to your terminal.",
        "`docker logs` shows both stdout and stderr.",
        "The json-file driver is the default unless daemon.json sets another one.",
        "The build output is compressed into a single file before upload.",
        "Unknown keys in a service are refused by Compose.",
        "`cpus: 0.5` works as a number or a quoted string."
    ]

    @Test(arguments: quiet)
    func neighboursReadNothing(answer: String) {
        #expect(kinds(answer).isEmpty, "\(answer)")
    }

    /// True history, CI "deploy" and "logs" talk, and short replies to questions about two topics: the kinds of text
    /// that ComposeResourcesClaimKit 1.0.0 misread after its release. Each reads nothing, or only what holds.
    static let plainTalk: [(question: String, answer: String)] = [
        (loggingQuestion, "Before Docker 20.10, `docker logs` didn't work with the `syslog` driver; now it reads the "
            + "local cache."),
        (loggingQuestion, "Years ago `docker logs` only worked with json-file and journald, but today it reads gelf too."),
        (loggingQuestion, "In Docker 19.03, `docker logs` refused to read a `gelf` container."),
        (loggingQuestion, "It used to be that `max-size` had to be quoted."),
        ("I set `restart: always` and `max-size: \"10m\"`. Does `docker compose restart` apply the new restart policy?",
         "Yes, it restarts the container with the policy it already has."),
        ("Our healthcheck fails and we use the gelf driver. Why is the container unhealthy?",
         "The healthcheck command exits non-zero; `docker logs` still shows the app output."),
        (loggingQuestion, "The deploy job logs show `docker compose up -d` recreated the container."),
        ("Does `restart: unless-stopped` change how `max-file` works?", "No, that only affects the restart policy."),
        (loggingQuestion, "The deploy didn't work because the logging driver couldn't reach fluentd."),
        (loggingQuestion, "Restarting the deploy pipeline didn't apply the new logging settings; the job never ran "
            + "`docker compose up -d`."),
        (loggingQuestion, "In the past we used `--log-opt max-size=10m` on `docker run`; now it's in the compose file."),
        (loggingQuestion, "The local driver compresses rotated files by default.")
    ]

    /// True statements from the other side of a fact, found by a probe after 1.0.0 was tagged: 1.0.0 flagged all
    /// eight (`max-file` with `max-size`, `compress` with three files, what `docker compose config` does catch,
    /// rotated files still within `max-file`, `compress` as a quoted string, an unchanged `logging:` block).
    static let otherSide = [
        "`max-file` works together with `max-size`.",
        "`max-file: 3` together with `max-size: 10m` keeps only three files.",
        "`compress: \"true\"` works with `max-file: \"3\"`.",
        "`docker compose config` catches an unquoted `compress: true`.",
        "`docker compose config` rejects `driver_opts` under `logging:`.",
        "Rotated files are kept until `max-file` is reached, and `docker logs` still reads them.",
        "`compress` must be a quoted string.",
        "If nothing in `logging:` changed, `docker compose up -d` keeps the same container."
    ]

    @Test(arguments: otherSide)
    func theOtherSideIsNotFlagged(answer: String) {
        let report = checker.check(answer, context: "How do I cap container logs in docker compose?")
        #expect(report.flagged.isEmpty, "\(answer): \(report.findings)")
    }

    @Test func plainTalkReadsNothingWrong() {
        for (question, answer) in Self.plainTalk {
            let report = checker.check(answer, context: question)
            #expect(report.flagged.isEmpty && report.findings.isEmpty, "\(answer): \(report.findings)")
        }
        #expect(kinds("It keeps the old one.", context: "Does `docker compose restart` pick up my new `max-size`?")
            == [.statement(.restartAppliesLogging, says: false)])
    }
}
