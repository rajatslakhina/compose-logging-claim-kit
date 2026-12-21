import Foundation

/// Reads the `logging:` blocks of a compose file the answer shows, and returns what Compose 2.32.4 or Engine 27.4
/// refused. A refusal that depends on the host (a plugin driver that is not installed, a `fluentd` server that is not
/// listening) is left alone.
enum LoggingFileReader {
    /// A service's keys, as dotted paths below the service (`logging.options.max-size`), with their raw values.
    typealias Keys = [String: String]

    /// The drivers measured refusing the rotation options.
    static let remoteDrivers: Set<String> = ["syslog", "gelf", "fluentd", "awslogs", "splunk"]
    static let rotationOptions: Set<String> = ["max-size", "max-file", "compress"]
    static let modes: Set<String> = ["blocking", "non-blocking"]

    static func problems(_ block: AnswerBlock) -> [LoggingProblem] {
        let file = parse(block)
        return (file.topLevelLogging ? [.topLevelLogging] : []) + file.services.flatMap(problems(in:))
    }

    static func problems(in keys: Keys) -> [LoggingProblem] {
        guard keys.keys.contains(where: { $0 == "logging" || $0.hasPrefix("logging.") }) else { return [] }
        var found: [LoggingProblem] = []
        if keys.keys.contains(where: { $0 == "logging.driver_opts" || $0.hasPrefix("logging.driver_opts.") }) {
            found.append(.driverOptsKey)
        }
        let driver = keys["logging.driver"].map { unquoted($0).lowercased() }
        let options = keys.compactMap { key, value -> (String, String)? in
            key.hasPrefix("logging.options.") ? (String(key.dropFirst("logging.options.".count)), value) : nil
        }.sorted { $0.0 < $1.0 }
        var booleans: Set<String> = []
        for (option, value) in options where isBoolean(value) {
            booleans.insert(option)
            found.append(.booleanValue(option: option, value: value))
        }
        for (option, _) in options {
            if let driver, remoteDrivers.contains(driver), rotationOptions.contains(option) {
                found.append(.optionNotForDriver(option: option, driver: driver))
            }
            if ["max_size", "max_file"].contains(option), driver == nil || driver == "json-file" || driver == "local" {
                found.append(.misspelledOption(option))
            }
        }
        // `json-file` is the daemon's default when no driver is named.
        if driver == nil || driver == "json-file" {
            found += fileProblems(Dictionary(uniqueKeysWithValues: options), booleans: booleans)
        }
        if driver == "gelf", !options.contains(where: { $0.0 == "gelf-address" }) {
            found.append(.gelfWithoutAddress)
        }
        if let mode = options.first(where: { $0.0 == "mode" }).map({ unquoted($0.1) }),
           !modes.contains(mode.lowercased()) {
            found.append(.invalidMode(mode))
        }
        return found
    }

    static func fileProblems(_ options: [String: String], booleans: Set<String>) -> [LoggingProblem] {
        var found: [LoggingProblem] = []
        if let size = options["max-size"].map(unquoted),
           size.range(of: #"^[0-9.]+ ?[mg]i$"#, options: [.regularExpression, .caseInsensitive]) != nil {
            found.append(.kubernetesSuffix(size))
        }
        let files = options["max-file"].flatMap { Int(unquoted($0)) }
        if let raw = options["max-file"], let files, files < 1 { found.append(.maxFileBelowOne(unquoted(raw))) }
        if let compress = options["compress"], !booleans.contains("compress"),
           ["true", "1", "t"].contains(unquoted(compress).lowercased()), (files ?? 1) < 2 {
            found.append(.compressWithoutFiles)
        }
        return found
    }

    /// An unquoted YAML 1.2 boolean.
    static func isBoolean(_ value: String) -> Bool {
        ["true", "false"].contains(value.lowercased())
    }

    static func unquoted(_ value: String) -> String {
        guard value.count >= 2, let first = value.first, first == "\"" || first == "'", value.last == first else {
            return value
        }
        return String(value.dropFirst().dropLast())
    }

    struct File {
        var services: [Keys] = []
        var topLevelLogging = false
    }

    /// Each service under a top-level `services:`, as its dotted key paths, with `logging: *anchor` filled in from an
    /// anchored top-level block (`x-logging: &default-logging`).
    static func parse(_ block: AnswerBlock) -> File {
        guard block.lines.contains(where: { $0.hasPrefix("services:") }) else { return File() }
        var parser = Parser()
        for line in block.lines { parser.read(line) }
        var file = parser.file
        file.services = parser.order.compactMap { parser.services[$0] }
        return file
    }

    /// Reads a compose file line by line, keeping the path of keys above each line.
    struct Parser {
        var file = File()
        var services: [String: Keys] = [:]
        var order: [String] = []
        var anchors: [String: Keys] = [:]
        /// The anchor of the top-level block being read (`x-logging: &default-logging`).
        var anchor: String?
        var stack: [(indent: Int, key: String)] = []

        mutating func read(_ line: String) {
            let text = line.trimmed
            guard !text.isEmpty, !text.hasPrefix("#"), let (key, value) = LoggingFileReader.pair(text) else { return }
            let indent = line.prefix { $0 == " " }.count
            while let last = stack.last, last.indent >= indent { stack.removeLast() }
            stack.append((indent, key))
            let path = stack.map(\.key)
            if indent == 0 {
                if key == "logging" { file.topLevelLogging = true }
                anchor = value.hasPrefix("&") ? String(value.dropFirst()) : nil
            } else if let anchor {
                anchors[anchor, default: [:]][path.dropFirst().joined(separator: ".")] = value
            } else if path.count >= 2, path[0] == "services" {
                service(path, value)
            }
        }

        mutating func service(_ path: [String], _ value: String) {
            let name = path[1]
            if services[name] == nil {
                services[name] = [:]
                order.append(name)
            }
            guard path.count >= 3 else { return }
            let dotted = path.dropFirst(2).joined(separator: ".")
            if value.hasPrefix("*"), let shared = anchors[String(value.dropFirst())] {
                for (key, sharedValue) in shared { services[name]?[dotted + "." + key] = sharedValue }
            } else {
                services[name]?[dotted] = value
            }
        }
    }

    /// `key: value` (the value may be empty); `nil` for a line without a plain key.
    static func pair(_ text: String) -> (String, String)? {
        guard let colon = text.firstIndex(of: ":") else { return nil }
        let key = String(text[..<colon])
        let after = text[text.index(after: colon)...]
        guard !key.isEmpty, key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" || $0 == "." }),
              after.isEmpty || after.hasPrefix(" ") else { return nil }
        var value = after.trimmed
        if let hash = value.range(of: " #") { value = value[..<hash.lowerBound].trimmed }
        return (key, value)
    }
}
