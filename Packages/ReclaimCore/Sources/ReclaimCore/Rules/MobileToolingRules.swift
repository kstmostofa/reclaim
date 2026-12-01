import Foundation

/// Emulator and simulator data.
public enum MobileToolingRules {
    public static func all(home: String) -> [any Rule] {
        [
            NamedEntryRule(
                id: "mobile.avdSnapshots", title: "Android emulator snapshots", names: ["snapshots"], siblingMarkers: ["config.ini"],
                category: .mobileTooling, level: .safe,
                reason: "Quick-boot snapshots of an Android emulator.",
                consequence: "The emulator cold-boots once and saves a new snapshot."
            ),
            NamedEntryRule(
                id: "mobile.avdUserData", title: "Android emulator user data",
                names: ["userdata-qemu.img", "userdata-qemu.img.qcow2"], directoriesOnly: false, siblingMarkers: ["config.ini"],
                category: .mobileTooling, level: .personal,
                reason: "Apps and data installed inside an Android emulator.",
                consequence: "The emulator starts as if factory reset; installed apps and their data are lost."
            ),
            LocationRule(
                id: "mobile.iosDeviceSupport", title: "iOS device support", path: home + "/Library/Developer/Xcode/iOS DeviceSupport",
                matchChildren: true,
                category: .mobileTooling, level: .rebuild,
                reason: "Debug symbols copied from a device running this iOS version.",
                consequence: "Xcode copies them again, which takes several minutes, next time that device is connected."
            ),
        ] + ["watchOS", "tvOS", "visionOS"].map { os in
            LocationRule(
                id: "mobile.\(os)DeviceSupport", title: "\(os) device support", path: home + "/Library/Developer/Xcode/\(os) DeviceSupport",
                matchChildren: true,
                category: .mobileTooling, level: .rebuild,
                reason: "Debug symbols copied from a device running this \(os) version.",
                consequence: "Xcode copies them again next time that device is connected."
            )
        } + [
            LocationRule(
                id: "mobile.xcodeArchives", title: "Xcode archive", path: home + "/Library/Developer/Xcode/Archives",
                matchChildren: true,
                category: .mobileTooling, level: .personal,
                reason: "Builds you archived in Xcode, with the symbols needed to read their crash reports.",
                consequence: "That build can no longer be exported or resubmitted, and its crash reports can't be symbolicated."
            ),
            LocationRule(
                id: "mobile.androidSystemImages", title: "Android system images", path: home + "/Library/Android/sdk/system-images",
                matchChildren: true,
                category: .mobileTooling, level: .rebuild,
                reason: "Android versions downloaded for the emulator.",
                consequence: "Emulators that use this version stop starting until you download it again in Android Studio's SDK Manager."
            ),
            LocationRule(
                id: "mobile.androidCache", title: "Android tools cache", path: home + "/.android/cache",
                category: .mobileTooling, level: .safe,
                reason: "Downloads cached by Android's SDK tools.",
                consequence: "Downloaded again when the tools need it."
            ),
            LocationRule(
                id: "mobile.fvmVersions", title: "Flutter SDK version", path: home + "/fvm/versions",
                matchChildren: true,
                category: .mobileTooling, level: .rebuild,
                reason: "A Flutter SDK installed by FVM.",
                consequence: "Run fvm install in projects that use this version."
            ),
            LocationRule(
                id: "mobile.coreSimulatorCaches", title: "Simulator caches", path: home + "/Library/Developer/CoreSimulator/Caches",
                category: .mobileTooling, level: .safe,
                reason: "Caches kept by the iOS Simulator.",
                consequence: "Recreated by the Simulator when needed."
            ),
        ]
    }
}
