import Testing
@testable import ComposeLoggingClaimKit

/// What makes a turn about Compose logging, and what keeps a turn out.
struct SceneTests {
    @Test func aComposeTurnAboutLogging() {
        let scene = checker.scene(for: "Use `max-size`.", context: "How do I cap logs in Docker Compose?")
        #expect(scene.aboutLogging && scene.ownMarker && !scene.pinned && !scene.foreign)
        let file = checker.scene(for: "```yaml\nservices:\n  api:\n    logging:\n      driver: local\n```")
        #expect(file.ownMarker)
    }

    @Test func otherToolsAreLeftAlone() {
        let jetpack = "In Jetpack Compose, logging is done with Log.d; the logs are not rotated."
        #expect(verdict(jetpack, context: "Jetpack Compose logging question") == .noClaims)
        let podman = "With podman-compose, `docker logs` doesn't work with `gelf`."
        #expect(checker.scene(for: podman).pinned)
        #expect(verdict(podman) == .noClaims)
        let k8s = "In Kubernetes, logs rotate at 10Mi. In Compose, `docker logs` doesn't work with `gelf`."
        #expect(checker.scene(for: k8s).foreign)
        #expect(kinds(k8s) == [.statement(.remoteDriversReadable, says: false)])
        #expect(!checker.scene(for: "The logs are rotated.", context: "").aboutLogging)
        #expect(checker.scene(for: "Yes.", context: "Does logrotate rotate files daily?").foreign)
        #expect(!checker.scene(for: "No.", context: "Can logrotate handle `docker logs` output?").foreign)
    }

    @Test func anEarlierTurnKeepsTheConversationOnLogging() {
        let earlier = checker.scene(for: "Use `max-size`.", context: "How do I cap logs in Docker Compose?")
        let later = SceneReader.read(answer: "Thanks.", context: "", earlier: earlier)
        #expect(later.aboutLogging && !later.ownMarker)
    }
}
