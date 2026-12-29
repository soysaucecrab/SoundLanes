import Foundation

/// Which processes belong to an app (SPEC §5).
public struct AppRule: Hashable, Sendable, Codable {
    public var bundleID: String
    /// Additional bundle IDs routed with the app, e.g. `com.apple.WebKit.GPU` for Safari.
    public var extraBundleIDs: [String]

    public init(bundleID: String, extraBundleIDs: [String] = []) {
        self.bundleID = bundleID
        self.extraBundleIDs = extraBundleIDs
    }
}

public enum AppMatcher {
    /// True if `processBundleID` equals one of the rule's IDs or is nested under it (`<id>.`).
    /// Processes without a bundle ID never match (SPEC §5.1).
    public static func matches(_ rule: AppRule, bundleID processBundleID: String) -> Bool {
        guard !processBundleID.isEmpty else { return false }
        let candidate = processBundleID.lowercased()
        return ([rule.bundleID] + rule.extraBundleIDs).contains { id in
            let id = id.lowercased()
            return !id.isEmpty && (candidate == id || candidate.hasPrefix(id + "."))
        }
    }

    /// Also true when the process belongs to the rule's app (helpers, the app's WebKit GPU process; SPEC §5.1).
    public static func matches(_ rule: AppRule, process: AudioProcess) -> Bool {
        if matches(rule, bundleID: process.bundleID) { return true }
        return process.isApp && !process.appBundleID.isEmpty
            && process.appBundleID.caseInsensitiveCompare(rule.bundleID) == .orderedSame
    }

    public static func select(_ rule: AppRule, from processes: [AudioProcess]) -> [AudioProcess] {
        processes.filter { matches(rule, process: $0) }
    }
}

/// What a single route should look like given the current hardware state.
public enum RoutePlan: Equatable, Sendable {
    case inactive(InactiveReason)
    /// Tap exactly these process objects, sorted, and play them on `deviceUID`.
    case active(processes: [AudioObject], deviceUID: String)

    public enum InactiveReason: Equatable, Sendable {
        /// Target device is not connected (SPEC §6, S2).
        case deviceMissing
        /// Target device is already the default output and the volume is 100%, so no tap is needed (S6).
        case deviceIsDefault
        /// No running process matches the rule.
        case noProcesses
    }
}

public enum RoutePlanner {
    /// - Parameter deviceUID: target device, or `DeviceRef.followDefault.uid` for the current default output.
    /// - Parameter volume: a tap is still needed on the default output when the app's volume is below 100%.
    public static func plan(
        rule: AppRule,
        deviceUID: String,
        volume: Float = 1,
        availableDeviceUIDs: Set<String>,
        defaultOutputUID: String?,
        processes: [AudioProcess]
    ) -> RoutePlan {
        let target = deviceUID == DeviceRef.followDefault.uid ? defaultOutputUID : deviceUID
        guard let target, availableDeviceUIDs.contains(target) else { return .inactive(.deviceMissing) }
        if target == defaultOutputUID, volume >= 1 { return .inactive(.deviceIsDefault) }
        let matched = AppMatcher.select(rule, from: processes).map(\.object).sorted { $0.id < $1.id }
        return matched.isEmpty ? .inactive(.noProcesses) : .active(processes: matched, deviceUID: target)
    }
}

/// Known special cases (SPEC §5.2).
public enum AppPresets {
    /// Safari plays through the shared WebKit GPU process.
    public static let webKitGPU = "com.apple.WebKit.GPU"

    private static let callApps: Set<String> = [
        "com.apple.FaceTime", "us.zoom.xos", "com.microsoft.teams2", "com.microsoft.teams", "com.cisco.webexmeetingsapp",
    ]

    /// Extra bundle IDs routed together with `bundleID` by default. Safari used to get `webKitGPU` here; its own
    /// GPU process is now found through the responsible process, without catching other WebKit apps.
    public static func defaultExtraBundleIDs(for bundleID: String) -> [String] {
        ResponsibleProcess.isAvailable || bundleID.caseInsensitiveCompare("com.apple.Safari") != .orderedSame
            ? [] : [webKitGPU]
    }

    /// A user-facing caveat for this app, if any.
    public static func warning(for rule: AppRule) -> String? {
        let ids = ([rule.bundleID] + rule.extraBundleIDs).map { $0.lowercased() }
        if ids.contains(webKitGPU.lowercased()) {
            return tr(ko: "모든 앱의 WebKit 소리 프로세스를 함께 옮기는 규칙이라 다른 WebKit 앱의 소리도 함께 라우팅됩니다.",
                      en: "This rule moves the WebKit audio process of every app, so other WebKit apps are routed too.")
        }
        if callApps.contains(where: { $0.lowercased() == rule.bundleID.lowercased() }) {
            return tr(ko: "통화 앱은 출력 장치를 기준으로 에코를 제거하므로 라우팅하면 상대방에게 에코가 들릴 수 있습니다.",
                      en: "Call apps cancel echo based on the output device, so others on the call may hear an echo if you route this app.")
        }
        return nil
    }

    /// Friendlier name for processes that are not apps themselves.
    public static func displayName(for bundleID: String) -> String? {
        bundleID == webKitGPU ? tr(ko: "Safari 및 WebKit 앱", en: "Safari and WebKit apps") : nil
    }
}
