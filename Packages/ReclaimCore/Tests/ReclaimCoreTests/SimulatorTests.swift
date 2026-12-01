import Foundation
import Testing
@testable import ReclaimCore

@Suite struct SimulatorTests {
    /// Shaped like `xcrun simctl runtime list -j` from Xcode 27.
    static let runtimes = """
    {
      "924416F3": {"build": "24A434", "deletable": true, "identifier": "924416F3",
                   "runtimeIdentifier": "com.apple.CoreSimulator.SimRuntime.iOS-27-0", "sizeBytes": 8067000161,
                   "state": "Ready", "version": "27.0"},
      "AAAA0001": {"deletable": false, "identifier": "AAAA0001",
                   "runtimeIdentifier": "com.apple.CoreSimulator.SimRuntime.watchOS-12-0", "sizeBytes": 3000000000, "version": "12.0"},
      "BBBB0002": {"deletable": true, "identifier": "BBBB0002",
                   "runtimeIdentifier": "com.apple.CoreSimulator.SimRuntime.xrOS-3-0", "sizeBytes": 6000000000, "version": "3.0"}
    }
    """

    /// Shaped like `xcrun simctl list devices -j`.
    static let devices = """
    {"devices": {
      "com.apple.CoreSimulator.SimRuntime.iOS-27-0": [
        {"udid": "D1", "name": "iPhone 18 Pro", "isAvailable": true, "dataPathSize": 1500000000,
         "lastUsedAt": "2026-11-30T10:00:00Z"},
        {"udid": "D2", "name": "iPad Air", "isAvailable": true, "dataPathSize": 900000000}
      ],
      "com.apple.CoreSimulator.SimRuntime.iOS-17-0": [
        {"udid": "OLD1", "name": "iPhone 15", "isAvailable": false, "dataPathSize": 2100000000,
         "availabilityError": "runtime profile not found", "lastUsedAt": "2024-01-02T03:04:05Z"}
      ]
    }}
    """

    @Test func parsesRuntimesAndUnavailableSimulators() throws {
        let items = try SimulatorClient.parse(runtimes: Self.runtimes, devices: Self.devices)
        #expect(items.map(\.name) == ["iOS 27.0", "visionOS 3.0", "iPhone 15"])
        let iOS = try #require(items.first)
        #expect(iOS.kind == .runtime && iOS.level == .rebuild && iOS.size == 8_067_000_161)
        #expect(iOS.detail == "2 simulators use it")
        #expect(iOS.lastUsed != nil)
        #expect(items[1].detail == "No simulators use it")
        let old = items[2]
        #expect(old.kind == .unavailableDevice && old.level == .safe && old.reference == "OLD1")
        #expect(old.path == "simulator:unavailableDevice:OLD1")
        #expect(old.detail == "runtime profile not found")
    }

    @Test func removesThroughSimctl() async {
        let fake = FakeDocker([
            "simctl runtime": CommandResult(status: 0, output: ""),
            "simctl delete": CommandResult(status: 1, output: "", error: "Unable to delete\nmore"),
        ])
        let client = SimulatorClient(runner: fake)
        let runtime = SimulatorItem(kind: .runtime, reference: "924416F3", name: "iOS 27.0", detail: "", size: 1, lastUsed: nil)
        let device = SimulatorItem(kind: .unavailableDevice, reference: "OLD1", name: "iPhone 15", detail: "", size: 1, lastUsed: nil)
        let outcomes = await client.remove([runtime, device])
        #expect(outcomes.map(\.error) == [nil, "Unable to delete"])
        #expect(fake.ran == [["simctl", "runtime", "delete", "924416F3"], ["simctl", "delete", "OLD1"]])
    }

    @Test func displayNames() {
        #expect(SimulatorClient.displayName(runtimeIdentifier: "com.apple.CoreSimulator.SimRuntime.tvOS-26-1", version: nil) == "tvOS 26.1")
        #expect(SimulatorClient.displayName(runtimeIdentifier: "com.apple.CoreSimulator.SimRuntime.xrOS-2-0", version: "2.0") == "visionOS 2.0")
    }
}
