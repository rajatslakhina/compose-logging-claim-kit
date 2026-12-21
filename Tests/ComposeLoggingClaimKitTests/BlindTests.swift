import Testing
@testable import ComposeLoggingClaimKit

/// Correct answers flagged, wrong answers caught and neighbours read, per blind set, on the released tree. The README
/// says when each set was measured: set 1 was tuned on; sets 2 and 3 were measured once on the first release candidate
/// and are spent; set 4 was written after the last fix and measured once on the released tree.
struct BlindTests {
    @Test(arguments: [("set1", 0, 10), ("set2", 0, 9), ("set3", 0, 10), ("set4", 0, 8)])
    func set(name: String, flaggedCorrect: Int, caught: Int) throws {
        let items = try Blind.load(name)
        #expect(items.count == 50)
        let flagged = items.filter { $0.kind == "correct" && !Blind.report($0).flagged.isEmpty }.map(\.id)
        #expect(flagged.count == flaggedCorrect, "\(name) flagged \(flagged)")
        #expect(items.filter { $0.kind == "wrong" && !Blind.report($0).flagged.isEmpty }.count == caught, "\(name)")
        let read = items.filter { $0.kind == "neighbour" && !Blind.report($0).findings.isEmpty }.map(\.id)
        #expect(read.isEmpty, "\(name) read \(read)")
    }
}
