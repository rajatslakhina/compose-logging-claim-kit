/// Phrases shared by several cues.
enum Cue {
    /// A clause about any of these is outside what was measured, whatever else it names.
    static let outOfScope = ["daemon.json", "log-opts", "log-driver", "dockerd", "--log-opt", "--log-driver",
                             "docker run", "kubernetes", "kubectl", "journald", "gcplogs", "logrotate"]
    static let accepted = ["accepted", "accepts", "accept", "fine", "works", "work", "ok", "okay", "allowed", "valid",
                           "supported", "supports", "support"]
    static let refused = ["refused", "refuses", "refuse", "rejected", "rejects", "reject", "error", "errors",
                          "errors out", "fails", "fail", "failed", "invalid", "complains", "stops", "blows up",
                          "unknown log opt"]
    /// "Won't start" holds its own negation, so it is listed with the phrases of the opposite meaning.
    static let startFails = ["won't start", "doesn't start", "does not start", "can't start", "cannot start",
                             "never starts", "will not start"]
    static let applied = ["applied", "applies", "apply", "takes effect", "take effect", "honored", "honoured",
                          "respected", "picked up", "picks up", "pick up", "used", "uses", "in effect"]
    static let rotation = ["rotate", "rotates", "rotated", "rotation", "rotating", "capped", "caps", "cap", "limit",
                           "limited", "limits", "bounded", "unbounded", "grow", "grows", "growing", "fill", "fills",
                           "unlimited", "forever", "10mb", "100mb", "10 mb", "100 mb", "max size", "size limit",
                           "truncated", "trimmed", "max-size"]
    static let reading = ["docker logs", "docker compose logs", "compose logs", "docker-compose logs", "logs command",
                          "the logs command"]
    static let remote = ["syslog", "gelf", "fluentd", "awslogs", "splunk", "remote driver", "remote drivers",
                         "remote logging driver", "remote logging drivers", "remote logging", "shipping driver",
                         "shipping drivers", "non-file driver", "non-file drivers", "dual logging"]
    static let none = ["driver: none", "none driver", "driver none", "none logging driver", "none log driver",
                       "logging driver none", "log driver none", "driver to none", "driver set to none",
                       "driver is none", "drivers: none", "logging: none"]
    /// "If nothing changed": a clause about an unchanged file says nothing about applying a change.
    static let unchanged = ["nothing changed", "nothing in", "unchanged", "if nothing", "no changes", "no change",
                            "didn't change", "hasn't changed", "has not changed", "not changed", "same file"]
    /// Words that put a change on the `logging:` block itself.
    static let loggingBlock = ["logging", "logging:", "log settings", "logging settings", "log options",
                               "logging options", "logging config", "logging configuration", "log config",
                               "max-size", "max-file", "logging driver", "log driver", "new log", "new logging",
                               "log rotation", "rotation settings", "logging block"]
    /// Words that put a sentence on log options rather than on any other value.
    static let logOptions = ["max-size", "max-file", "max_size", "max_file", "log opt", "log opts", "log option",
                             "log options", "logging option", "logging options", "logging:", "options:",
                             "logging driver", "log driver", "logging block", "option values", "compress",
                             "fluentd-async", "cache-disabled"]
}

extension FactCue {
    static let all: [FactCue] = (options + reading + changes).map { cue in
        var widened = cue
        widened.elsewhere += Cue.outOfScope
        return widened
    }

    static let options: [FactCue] = defaults + values + drivers
}
