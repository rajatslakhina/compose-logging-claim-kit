/// One general thing Compose 2.32.4 and Engine 27.4 do or do not do with a service's `logging:` block, measured with
/// `docker compose config`, `create`/`up`, `docker inspect`, `docker logs` and `docker compose logs`. A claim says it
/// happens (`true`) or not; it holds when that matches what was measured. "The rotation options" are `max-size`,
/// `max-file` and `compress`.
public enum LoggingFact: String, Sendable, Hashable, CaseIterable {
    /// Without `logging:` the container gets `json-file` (the daemon's default on a stock install).
    case defaultIsJsonFile
    /// The default `json-file` setup rotates or caps the log by itself.
    case defaultRotates
    /// `options:` without `driver:` are applied to the default driver.
    case optionsWithoutDriverApply
    /// A bare number as an option value (`max-file: 3`) is accepted.
    case bareNumbersAccepted
    /// An unquoted YAML boolean as an option value (`compress: true`) is accepted.
    case booleansAccepted
    /// `docker compose config` checks the option names and values.
    case configChecksOptions
    /// The rotation options work with any driver (`syslog`, `gelf`, `fluentd`, `awslogs`, `splunk`).
    case rotationOnAnyDriver
    /// An option the driver does not know (a typo such as `max_size`) is ignored.
    case unknownOptionsIgnored
    /// Kubernetes suffixes in `max-size` (`10Mi`, `1Gi`) are accepted.
    case kubernetesSuffixAccepted
    /// `max-file` without `max-size` rotates the log.
    case maxFileAloneRotates
    /// `compress: "true"` needs `max-file` of 2 or more.
    case compressNeedsFiles
    /// Lines rotated out are still shown by `docker logs`, or kept somewhere.
    case rotatedLinesKept
    /// `docker logs` and `docker compose logs` still read a container that logs to `syslog`, `gelf` or `fluentd`.
    case remoteDriversReadable
    /// `cache-disabled: "true"` stops `docker logs` from reading a remote driver's container.
    case cacheDisabledStopsReading
    /// `docker logs` reads, or Docker keeps, a container's output with `driver: none`.
    case noneReadable
    /// An attached `docker compose up` still prints the output with `driver: none`.
    case attachedShowsNone
    /// `fluentd` with no server listening stops the container from starting.
    case fluentdNeedsServer
    /// With `fluentd-async: "true"` the container starts without a server.
    case fluentdAsyncStarts
    /// `gelf` needs `gelf-address`.
    case gelfNeedsAddress
    /// A plugin driver such as `loki` works without installing its plugin.
    case pluginDriversBuiltIn
    /// `logging:` at the top level of the file is accepted (and applies to the services).
    case topLevelLoggingAccepted
    /// An `x-logging:` block with a YAML anchor, used by the services, works.
    case anchorWorks
    /// `driver_opts:` is accepted under `logging:`.
    case driverOptsAccepted
    /// `docker compose restart` applies a changed `logging:` block.
    case restartAppliesLogging
    /// `docker compose up -d` recreates the container with a changed `logging:` block.
    case upRecreates
    /// The logs survive `docker compose down`.
    case logsSurviveDown
    /// `mode: non-blocking` (with `max-buffer-size`) is accepted.
    case nonBlockingAccepted

    /// What was measured.
    public var truth: Bool {
        switch self {
        case .defaultRotates, .booleansAccepted, .configChecksOptions, .rotationOnAnyDriver, .unknownOptionsIgnored,
             .kubernetesSuffixAccepted, .maxFileAloneRotates, .rotatedLinesKept, .noneReadable,
             .pluginDriversBuiltIn, .topLevelLoggingAccepted, .driverOptsAccepted, .restartAppliesLogging,
             .logsSurviveDown:
            false
        default:
            true
        }
    }
}
