import Foundation

/// What the conversation shows that a logging claim is read against.
public struct LoggingScene: Sendable, Hashable {
    /// The conversation is about a Compose service's logging.
    public internal(set) var aboutLogging = false
    /// This turn is about it itself, not only an earlier turn.
    public internal(set) var ownMarker = false
    /// The turn speaks of a setup the measurements do not cover (Compose v1, podman, Swarm): nothing in it is judged.
    public internal(set) var pinned = false
    /// The turn also speaks of logging outside Docker (Kubernetes, logrotate, journalctl, an app's logger, a log
    /// shipper): only sentences that name Docker or Compose are read.
    public internal(set) var foreign = false

    public init() {}
}

enum SceneReader {
    static let dockerWords = ["docker", "compose", "container", "containers", "compose.yaml", "docker-compose.yml",
                              "docker-compose.yaml", "compose.yml", "services:", "docker compose", "docker-compose",
                              "compose file"]
    static let notCompose = ["jetpack compose", "compose multiplatform", "composable", "@composable", "compose ui",
                             "kotlin compose", "compose a message", "compose an email", "no docker", "without docker"]
    /// Words that put a turn on container logging (with Docker or Compose words around them).
    static let loggingWords = ["logging:", "logging", "logging driver", "log driver", "logging drivers", "log drivers",
                               "max-size", "max-file", "json-file", "docker logs", "docker compose logs",
                               "compose logs", "log rotation", "rotate logs", "rotating logs", "rotate the logs",
                               "logs rotate", "log options", "logging options", "log opts", "gelf", "syslog",
                               "fluentd", "awslogs", "splunk", "dual logging", "cache-disabled", "driver: none",
                               "none driver", "x-logging", "driver_opts", "log files", "log file", "container logs",
                               "loki", "fluentd-async", "gelf-address", "syslog-address", "max-buffer-size",
                               "non-blocking", "logs"]
    /// Keys and values only a container's logging setup has.
    static let composeKeys = ["logging:", "max-size", "max-file", "json-file", "x-logging", "driver_opts",
                              "fluentd-async", "gelf-address", "syslog-address", "cache-disabled", "max-buffer-size",
                              "docker logs", "docker compose logs"]
    static let pins = ["podman-compose", "podman compose", "podman", "compose v1", "docker-compose v1",
                       "docker-compose 1.", "compose 1.", "python docker-compose", "legacy docker-compose",
                       "docker-compose (v1)", "compose (v1)", "v1 docker-compose", "swarm", "docker stack deploy",
                       "docker service logs", "docker stack"]
    static let foreignWords = ["kubernetes", "k8s", "kubectl", "pod", "pods", "helm", "logrotate", "journalctl",
                               "systemd", "promtail", "fluent bit", "fluent-bit", "fluentbit", "vector", "logstash",
                               "filebeat", "winston", "log4j", "log4j2", "logback", "slf4j", "serilog", "nlog", "pino",
                               "bunyan", "logging module", "logging.basicconfig", "python logging", "ecs",
                               "task definition", "logconfiguration", "fargate", "cloudwatch agent", "kubelet",
                               "crictl", "rsyslog", "syslog-ng", "journald.conf", "rsyslog.conf", "logging.getlogger",
                               "getlogger", "console.log", "println", "nslog", "os_log", "oslog", "access_log",
                               "error_log", "uvicorn", "gunicorn", "django", "spring boot", "laravel", "rails"]

    static func read(answer: String, context: String, earlier: LoggingScene?) -> LoggingScene {
        var scene = LoggingScene()
        let all = answer + "\n" + context
        let folded = Sentences.plain(all)
        let composeFile = AnswerBlocks.split(all).contains { block in
            guard case .code = block.kind else { return false }
            return block.lines.contains { $0.hasPrefix("services:") }
        }
        let marker = Words.containsAny(folded, loggingWords)
        // `max-size`, `json-file`, `docker logs`: words only a container's logging has.
        let composeKey = Words.containsAny(folded, composeKeys)
        let docker = (Words.containsAny(folded, dockerWords) || composeFile || composeKey)
            && !(Words.containsAny(folded, notCompose) && !Words.containsAny(folded, ["docker"]))
        scene.ownMarker = docker && marker
        scene.aboutLogging = earlier?.aboutLogging == true || scene.ownMarker
        scene.pinned = Words.containsAny(folded, pins)
        // A question that names other logging and nothing of Docker puts the turn there.
        let question = Sentences.plain(context)
        let foreignQuestion = Words.containsAny(question, foreignWords)
            && !Words.containsAny(question, dockerWords.filter { !$0.hasPrefix("container") } + composeKeys)
        scene.foreign = Words.containsAny(Sentences.plain(answer), foreignWords) || foreignQuestion
        return scene
    }
}
