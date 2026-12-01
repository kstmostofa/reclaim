import Foundation

/// A Simulator runtime, or a simulator that can no longer start because its runtime is gone.
public struct SimulatorItem: Sendable, Identifiable, Hashable {
    public enum Kind: String, Sendable, Hashable {
        case runtime, unavailableDevice

        public var level: SafetyLevel {
            switch self {
            case .runtime: .rebuild
            case .unavailableDevice: .safe
            }
        }

        public var title: String {
            switch self {
            case .runtime: "Simulator runtime"
            case .unavailableDevice: "Unavailable simulator"
            }
        }

        public var systemImage: String {
            switch self {
            case .runtime: "iphone.gen3"
            case .unavailableDevice: "iphone.slash"
            }
        }

        public var reason: String {
            switch self {
            case .runtime: "A version of iOS, watchOS, tvOS or visionOS that Xcode downloaded to run simulators."
            case .unavailableDevice: "This simulator's runtime is no longer installed, so it can't start. Only its data is left."
            }
        }

        public var consequence: String {
            switch self {
            case .runtime: "Simulators for this version stop working until you download it again in Xcode › Settings › Components."
            case .unavailableDevice: "Nothing you can still use; apps installed in it are already unreachable."
            }
        }
    }

    public let kind: Kind
    /// The runtime's identifier, or the simulator's UDID.
    public let reference: String
    public let name: String
    public let detail: String
    public let size: Int64
    public let lastUsed: Date?

    public var id: String { path }
    public var level: SafetyLevel { kind.level }
    /// A stable identifier that never collides with a file path.
    public var path: String { "simulator:\(kind.rawValue):\(reference)" }

    public var deletionItem: DeletionItem {
        DeletionItem(path: path, size: size, title: "\(kind.title) \(name)", category: .mobileTooling, level: kind.level)
    }
}

/// Lists and removes Simulator runtimes and unavailable simulators through `xcrun simctl`, the way Xcode does.
public struct SimulatorClient: Sendable {
    public static let xcrun = "/usr/bin/xcrun"
    let runner: any CommandRunning
    let executable: String

    public init(runner: any CommandRunning = ProcessRunner(), executable: String = SimulatorClient.xcrun) {
        self.runner = runner
        self.executable = executable
    }

    public enum SimulatorError: LocalizedError {
        case notInstalled
        case commandFailed(String)

        public var errorDescription: String? {
            switch self {
            case .notInstalled: "Xcode's Simulator tools aren't installed."
            case .commandFailed(let message): message
            }
        }
    }

    /// Runtimes macOS lets you delete, and unavailable simulators, largest first.
    public func items() async throws -> [SimulatorItem] {
        guard FileManager.default.isExecutableFile(atPath: executable) else { throw SimulatorError.notInstalled }
        let devices = try await run(["simctl", "list", "devices", "-j"])
        let runtimes = try await run(["simctl", "runtime", "list", "-j"])
        return try Self.parse(runtimes: runtimes, devices: devices)
    }

    /// Removes one item. Returns nil on success, or simctl's reason for refusing.
    public func remove(_ item: SimulatorItem) async -> String? {
        let arguments = switch item.kind {
        case .runtime: ["simctl", "runtime", "delete", item.reference]
        case .unavailableDevice: ["simctl", "delete", item.reference]
        }
        do {
            let result = try await runner.run(executable, arguments, timeout: 600)
            return result.status == 0 ? nil : (Self.firstLine(result.error) ?? "simctl refused to remove it.")
        } catch {
            return error.localizedDescription
        }
    }

    /// Removes items one by one, as deletion outcomes for the history.
    public func remove(_ items: [SimulatorItem], onProgress: @Sendable (DeletionOutcome) -> Void = { _ in }) async -> [DeletionOutcome] {
        var outcomes: [DeletionOutcome] = []
        for item in items {
            if Task.isCancelled { break }
            let outcome = DeletionOutcome(item: item.deletionItem, error: await remove(item))
            outcomes.append(outcome)
            onProgress(outcome)
        }
        return outcomes
    }

    private func run(_ arguments: [String]) async throws -> String {
        let result = try await runner.run(executable, arguments, timeout: 120)
        guard result.status == 0 else {
            throw SimulatorError.commandFailed(Self.firstLine(result.error) ?? "xcrun \(arguments.joined(separator: " ")) failed.")
        }
        return result.output
    }

    // MARK: Parsing

    /// Parses `simctl runtime list -j` and `simctl list devices -j`.
    static func parse(runtimes runtimeJSON: String, devices deviceJSON: String) throws -> [SimulatorItem] {
        guard let runtimes = try JSONSerialization.jsonObject(with: Data(runtimeJSON.utf8)) as? [String: [String: Any]],
              let devicesRoot = try JSONSerialization.jsonObject(with: Data(deviceJSON.utf8)) as? [String: Any],
              let devicesByRuntime = devicesRoot["devices"] as? [String: [[String: Any]]]
        else { throw SimulatorError.commandFailed("simctl's output could not be read.") }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoPlain = ISO8601DateFormatter()
        func date(_ value: Any?) -> Date? {
            guard let text = value as? String else { return nil }
            return iso.date(from: text) ?? isoPlain.date(from: text)
        }

        var items: [SimulatorItem] = []
        for runtime in runtimes.values where runtime["deletable"] as? Bool == true {
            guard let identifier = runtime["identifier"] as? String else { continue }
            let runtimeID = runtime["runtimeIdentifier"] as? String ?? ""
            let name = displayName(runtimeIdentifier: runtimeID, version: runtime["version"] as? String)
            let simulators = devicesByRuntime[runtimeID] ?? []
            let used = simulators.compactMap { date($0["lastUsedAt"]) }.max()
            let detail = simulators.isEmpty ? "No simulators use it"
                : "\(simulators.count) \(simulators.count == 1 ? "simulator uses" : "simulators use") it"
            items.append(SimulatorItem(kind: .runtime, reference: identifier, name: name, detail: detail,
                                       size: Self.int64(runtime["sizeBytes"]) ?? 0, lastUsed: used))
        }
        for (runtimeID, simulators) in devicesByRuntime {
            for device in simulators where device["isAvailable"] as? Bool == false {
                guard let udid = device["udid"] as? String else { continue }
                let version = displayName(runtimeIdentifier: runtimeID, version: nil)
                items.append(SimulatorItem(
                    kind: .unavailableDevice, reference: udid,
                    name: device["name"] as? String ?? udid,
                    detail: (device["availabilityError"] as? String) ?? "Needs \(version), which isn't installed",
                    size: Self.int64(device["dataPathSize"]) ?? 0, lastUsed: date(device["lastUsedAt"])
                ))
            }
        }
        return items.sorted { $0.size > $1.size }
    }

    /// "com.apple.CoreSimulator.SimRuntime.iOS-27-0" → "iOS 27.0".
    static func displayName(runtimeIdentifier: String, version: String?) -> String {
        let last = runtimeIdentifier.split(separator: ".").last.map(String.init) ?? runtimeIdentifier
        let parts = last.split(separator: "-")
        guard let platform = parts.first else { return runtimeIdentifier }
        let number = version ?? parts.dropFirst().joined(separator: ".")
        let platformName = platform == "xrOS" ? "visionOS" : String(platform)
        return number.isEmpty ? platformName : "\(platformName) \(number)"
    }

    static func int64(_ value: Any?) -> Int64? {
        switch value {
        case let number as NSNumber: number.int64Value
        case let text as String: Int64(text)
        default: nil
        }
    }

    static func firstLine(_ text: String) -> String? {
        text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
    }
}
