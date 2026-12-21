/// The sentences the kit writes for a wrong claim.
enum Wording {
    static func fact(_ fact: LoggingFact) -> String {
        switch fact {
        case .defaultIsJsonFile:
            "Without `logging:` the container gets the daemon's default driver, which is `json-file` on a stock "
                + "Docker install."
        case .defaultRotates:
            "The default `json-file` setup does not rotate: no `max-size` is set and the log grows until you set "
                + "`max-size` (and `max-file`) yourself. Docker sets no 10 MB or 100 MB cap on it."
        case .optionsWithoutDriverApply:
            "`options:` without `driver:` are applied to the daemon's default driver (`json-file` on a stock daemon)."
        case .bareNumbersAccepted:
            "A bare number such as `max-file: 3` is accepted: Compose turns it into the string `\"3\"`. Only YAML "
                + "booleans (`compress: true`) have to be quoted."
        case .booleansAccepted:
            "An unquoted YAML boolean is refused: `compress: true` stops Compose with \"must be a string, number or "
                + "null\". Write `compress: \"true\"`."
        case .configChecksOptions:
            "`docker compose config` does not check logging option names or values; the Engine refuses a bad name "
                + "when the container is created and a bad value when it starts."
        default:
            options(fact)
        }
    }

    static func options(_ fact: LoggingFact) -> String {
        switch fact {
        case .rotationOnAnyDriver:
            "`max-size`, `max-file` and `compress` belong to the `json-file` and `local` drivers: `syslog`, `gelf`, "
                + "`fluentd`, `awslogs` and `splunk` refuse them (\"unknown log opt 'max-size'\")."
        case .unknownOptionsIgnored:
            "An option the driver does not know is refused, not ignored: `max_size` fails with \"unknown log opt "
                + "'max_size' for json-file log driver\"."
        case .kubernetesSuffixAccepted:
            "`max-size` does not take Kubernetes suffixes: `10Mi` stops the container with \"invalid suffix: 'mi'\". "
                + "Write `10m`, `10M` or `10MB`."
        case .maxFileAloneRotates:
            "`max-file` does nothing without `max-size`: nothing rotates until `max-size` is set too."
        case .compressNeedsFiles:
            "`compress: \"true\"` needs `max-file` of 2 or more; with the default of 1 the container fails to start "
                + "(\"compress cannot be true when max-file is less than 2\")."
        case .rotatedLinesKept:
            "Rotation discards old lines: `docker logs` shows only what is left in the current files, and the "
                + "rotated-out lines are gone."
        default:
            reading(fact)
        }
    }

    static func reading(_ fact: LoggingFact) -> String {
        switch fact {
        case .remoteDriversReadable, .cacheDisabledStopsReading:
            "`docker logs` and `docker compose logs` still read a container that logs to `syslog`, `gelf` or "
                + "`fluentd`: Docker keeps a local copy (dual logging) unless `cache-disabled: \"true\"` turns it off."
        case .noneReadable:
            "With `driver: none` nothing is kept: `docker logs` refuses (\"configured logging driver does not "
                + "support reading\") and `docker compose logs` prints nothing."
        case .attachedShowsNone:
            "With `driver: none` an attached `docker compose up` still prints the container's output; only the "
                + "stored copy is gone."
        case .fluentdNeedsServer, .fluentdAsyncStarts:
            "With `fluentd` and no server listening the container does not start (\"failed to initialize logging "
                + "driver\"); `fluentd-async: \"true\"` lets it start without one."
        case .gelfNeedsAddress:
            "`gelf` needs `gelf-address`; without it the container is refused (\"gelf-address is a required "
                + "parameter\")."
        case .pluginDriversBuiltIn:
            "A driver such as `loki` is a plugin: it works only after `docker plugin install`, otherwise the "
                + "container is refused (\"plugin not found\")."
        case .nonBlockingAccepted:
            "`mode: non-blocking` (with `max-buffer-size`) is accepted; the only modes are `blocking` and "
                + "`non-blocking`."
        default:
            changes(fact)
        }
    }

    static func changes(_ fact: LoggingFact) -> String {
        switch fact {
        case .topLevelLoggingAccepted, .anchorWorks:
            "`logging:` is a service key; at the top of the file Compose refuses it (\"Additional property logging "
                + "is not allowed\"). To share one block, put it under `x-logging: &name` and use `logging: *name`."
        case .driverOptsAccepted:
            "The key under `logging:` is `options:`; `driver_opts:` is refused there (\"Additional property "
                + "driver_opts is not allowed\")."
        case .restartAppliesLogging, .upRecreates:
            "`docker compose restart` keeps the old container and its old log settings; `docker compose up -d` "
                + "recreates the container with the new `logging:` block."
        default:
            "`docker compose down` removes the containers, and their logs go with them."
        }
    }

    static func problem(_ problem: LoggingProblem) -> String {
        switch problem {
        case let .optionNotForDriver(option, driver):
            "`\(option)` is refused by the `\(driver)` driver (\"unknown log opt\"); the rotation options belong to "
                + "`json-file` and `local`."
        case let .misspelledOption(option):
            "`\(option)` is refused (\"unknown log opt\"); the option is spelled "
                + "`\(option.replacingOccurrences(of: "_", with: "-"))`."
        case let .booleanValue(option, value):
            "`\(option): \(value)` is refused by Compose (\"must be a string, number or null\"); quote it: "
                + "`\(option): \"\(value)\"`."
        case let .kubernetesSuffix(value):
            "`max-size: \(value)` stops the container (\"invalid suffix\"); write `m`, `M` or `MB`, not `Mi`/`Gi`."
        case let .maxFileBelowOne(value):
            "`max-file: \"\(value)\"` stops the container (\"max-file cannot be less than 1\")."
        case .compressWithoutFiles:
            fact(.compressNeedsFiles)
        case .gelfWithoutAddress:
            fact(.gelfNeedsAddress)
        case let .invalidMode(value):
            "`mode: \(value)` is refused (\"logging mode not supported\"); use `blocking` or `non-blocking`."
        case .driverOptsKey:
            fact(.driverOptsAccepted)
        case .topLevelLogging:
            fact(.topLevelLoggingAccepted)
        }
    }

    /// The code line a file problem rests on.
    static func line(_ problem: LoggingProblem) -> String {
        switch problem {
        case let .optionNotForDriver(option, driver): "\(option) on the \(driver) driver"
        case let .misspelledOption(option): "options: \(option)"
        case let .booleanValue(option, value): "\(option): \(value)"
        case let .kubernetesSuffix(value): "max-size: \(value)"
        case let .maxFileBelowOne(value): "max-file: \(value)"
        case .compressWithoutFiles: "compress with max-file below 2"
        case .gelfWithoutAddress: "gelf without gelf-address"
        case let .invalidMode(value): "mode: \(value)"
        case .driverOptsKey: "logging: driver_opts:"
        case .topLevelLogging: "logging: at the top level"
        }
    }
}
