import Testing
@testable import ComposeLoggingClaimKit

/// The reader's verdict on each compose file the oracle ran, against what Compose and the Engine did with it.
struct ParityTests {
    /// Refused only because of this machine (no Loki plugin installed, no fluentd server listening): the kit does not
    /// know the host, so it stays silent.
    static let hostDependent: Set<String> = ["unknownDriver", "fluentdNoServer"]
    /// Created without complaint, because the Engine checks option values only when the container starts; their `up`
    /// twins (`sizeMi`, `maxFileZero`, `compressOneFile`) were refused.
    static let startOnly: Set<String> = ["sizeMiCreate", "maxFileZeroCreate", "compressOneFileCreate"]

    @Test func everyRefusalIsFoundAndNothingElse() throws {
        let cases = try Oracle.load()
        #expect(cases.count == 65)
        var refused = 0
        for (name, entry) in cases where !Self.hostDependent.contains(name) {
            guard let config = entry.config else { continue }
            let failed = config.exit != 0 || (entry.create?.exit ?? 0) != 0 || Self.startOnly.contains(name)
            if failed { refused += 1 }
            #expect(problems(entry.file).isEmpty != failed, "\(name): \(problems(entry.file))")
        }
        #expect(refused == 26)
    }

    @Test func createChecksNamesAndStartChecksValues() throws {
        let cases = try Oracle.load()
        for name in ["typoOptionCreate", "maxSizeOnSyslogCreate"] {
            #expect(cases[name]?.create?.exit == 1, "\(name)")
            #expect(cases[name]?.create?.error.contains("unknown log opt") == true, "\(name)")
        }
        for name in Self.startOnly {
            #expect(cases[name]?.config?.exit == 0 && cases[name]?.create?.exit == 0, "\(name)")
        }
        for name in ["sizeMi", "maxFileZero", "compressOneFile"] {
            #expect(cases[name]?.create?.error.contains("failed to initialize logging driver") == true, "\(name)")
        }
    }

    @Test func measuredValuesMatchTheFacts() throws {
        let cases = try Oracle.load()
        func read(_ name: String) throws -> Oracle.Logs { try #require(cases[name]?.logs) }
        // Facts 1-3: the default driver, no rotation, options without a driver.
        #expect(cases["defaultDriver"]?.inspect?.log.Type == "json-file")
        #expect(cases["defaultDriver"]?.inspect?.log.Config.isEmpty == true)
        #expect(try read("noRotationKeeps").docker.lines == 400)
        #expect(cases["optionsWithoutDriver"]?.inspect?.log.Type == "json-file")
        // Fact 4: a bare number becomes a string.
        #expect(cases["bareNumberMaxFile"]?.inspect?.log.Config["max-file"] == "3")
        // Facts 10 and 12: `max-file` alone keeps everything; rotation discards.
        #expect(try read("maxFileOnlyKeeps").docker.lines == 400)
        #expect(try read("rotationDiscards").docker.lines < 400)
        #expect(try read("localRotationDiscards").compose.lines < 400)
        // Facts 13-15: dual logging, the cache switch, `none`.
        for name in ["syslogUdp", "gelfUdp", "fluentdAsync"] {
            #expect(try read(name).docker.exit == 0 && read(name).docker.lines >= 1, "\(name)")
        }
        #expect(try read("dualLoggingOff").docker.exit == 1)
        #expect(try read("noneDriver").docker.exit == 1 && read("noneDriver").compose.lines == 0)
        // Fact 16: attached `up` prints with `none`.
        #expect(cases["noneAttached"]?.attached?.stdout.contains("hello-from-s") == true)
        // Facts 22-23: `restart` keeps the old settings, `up -d` recreates, `down` leaves nothing.
        let changed = try Oracle.changed()
        #expect(changed.restart.after.id == changed.before.id)
        #expect(changed.restart.after.log.Config["max-size"] == "1m")
        #expect(changed.up.after.id != changed.before.id)
        #expect(changed.up.after.log.Config["max-size"] == "5m")
        #expect(changed.logsAfterDown.lines == 0)
    }
}
