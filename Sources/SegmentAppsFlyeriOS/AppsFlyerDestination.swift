import AppsFlyerLib
import Foundation
import Segment

/// Bridges Segment Analytics-Swift and the AppsFlyer SDK adapter channel.
/// The host app owns AppsFlyer setup and start; this destination never touches either.
public final class AppsFlyerDestination: NSObject, DestinationPlugin, VersionedPlugin, AdapterListener {
    private static let pluginVersion = "7.1.0"
    private static let installSentKey = "AF_Install_Attr_Sent" // same key the 6.x destination used
    private static let filteredEvents: Set<String> = [
        "Install Attributed", "Organic Install", "Deep Link Opened", "Direct Deep Link",
        "Deferred Deep Link", "Application Backgrounded", "Application Opened", "Application Foregrounded",
    ]

    private enum ConversionResult {
        case success([String: Any])
        case failure(Error)
    }

    public let key = "AppsFlyer"
    public let type = PluginType.destination
    public let timeline = Timeline()
    public var analytics: Analytics? {
        get { lock.lock(); defer { lock.unlock() }; return _analytics }
        set { lock.lock(); defer { lock.unlock() }; _analytics = newValue }
    }

    private let register: (AdapterListener) -> AdapterReporter?
    private let unregister: (AdapterListener) -> Void
    private let userDefaults: UserDefaults
    private let trackOverride: ((String, [String: Any]?) -> Void)?

    // Guards the state below. Segment and reporter calls happen outside it.
    private let lock = NSLock()
    private var reporter: AdapterReporter?
    private var isShutDown = false
    private var attributionEnabled = false
    private var pending: ConversionResult?
    private weak var _analytics: Analytics?
    private var pendingDeepLinks: [(name: String, properties: [String: Any])] = []

    // Serializes the sent-once check, the Install Attributed track, and the flag write.
    private let installLock = NSLock()
    // Serializes adapter registration (always acquired outside `lock`).
    private let registerLock = NSLock()

    public override convenience init() {
        self.init(
            register: { AppsFlyerLib.shared().registerAdapterListener($0) },
            unregister: { AppsFlyerLib.shared().unregisterAdapterListener($0) },
            userDefaults: .standard,
            track: nil
        )
    }

    // The SDK never replays results to a late listener, so register here and not at the first settings update.
    init(
        register: @escaping (AdapterListener) -> AdapterReporter?,
        unregister: @escaping (AdapterListener) -> Void,
        userDefaults: UserDefaults,
        track: ((String, [String: Any]?) -> Void)?
    ) {
        self.register = register
        self.unregister = unregister
        self.userDefaults = userDefaults
        self.trackOverride = track
        super.init()
        registerAndReportPluginInfo()
    }

    public static func version() -> String { pluginVersion }

    // MARK: - Plugin

    public func update(settings: Settings, type: UpdateType) {
        let integration = settings.integrationSettings(forKey: key)

        lock.lock()
        // al: spec override, tech design/Jira registers on initial update only vs conversation instruction to keep retrying while reporter == nil. Leave until the artifact catches up.
        let needsRetry = !isShutDown && reporter == nil
        var held: ConversionResult?
        // al: spec override, tech design/Jira resolves trackAttributionData once on initial update and clears pending when false vs conversation instruction to re-read on every update and keep pending until enabled. Leave until the artifact catches up.
        // On an offline first launch Segment delivers built-in defaults with no AppsFlyer entry.
        if let integration {
            attributionEnabled = Self.isTrue(integration["trackAttributionData"])
            if attributionEnabled {
                held = pending
                pending = nil
            }
        }
        lock.unlock()

        if needsRetry { registerAndReportPluginInfo() }
        if let held { forward(held) }
    }

    // Segment gives a re-added instance a refresh, not an initial update, so a destination that was shut down
    // registers again here.
    public func configure(analytics: Analytics) {
        lock.lock()
        _analytics = analytics
        let deepLinks = pendingDeepLinks
        pendingDeepLinks = []
        lock.unlock()
        apply { $0.configure(analytics: analytics) }
        for link in deepLinks { emit(link.name, link.properties) }

        lock.lock()
        let wasShutDown = isShutDown
        isShutDown = false
        lock.unlock()
        if wasShutDown { registerAndReportPluginInfo() }
    }

    // The SDK holds the listener weakly, but a host can keep a removed destination alive.
    public func shutdown() {
        lock.lock()
        reporter = nil
        isShutDown = true
        pendingDeepLinks = []
        lock.unlock()
        unregister(self)
    }

    public func identify(event: IdentifyEvent) -> IdentifyEvent? { event }

    public func track(event: TrackEvent) -> TrackEvent? {
        guard !Self.filteredEvents.contains(event.event) else { return nil }

        var values = event.properties?.dictionaryValue ?? [:]
        if let revenue = Self.revenue(values["revenue"]),
           let currency = values["currency"] as? String {
            values["af_revenue"] = revenue
            values["af_currency"] = currency
            values.removeValue(forKey: "revenue")
            values.removeValue(forKey: "currency")
        }

        lock.lock()
        var currentReporter = reporter
        let shouldRetry = !isShutDown && currentReporter == nil
        lock.unlock()

        // al: spec override, tech design/Jira registers on initial update only vs conversation instruction to retry on track while reporter == nil and log drops. Leave until the artifact catches up.
        if shouldRetry {
            currentReporter = registerAndReportPluginInfo()
        }

        guard let currentReporter else {
            analytics?.log(message: "AppsFlyer SDK unavailable; dropped event '\(event.event)'")
            return event
        }
        currentReporter.reportEvent(name: event.event, values: values)
        return event
    }

    // MARK: - AdapterListener

    public func onConversionDataReady(data: [String: Any]) { handle(.success(data)) }

    public func onConversionDataFailed(error: Error) { handle(.failure(error)) }

    public func onDeepLinkResolved(result: DeepLinkResult) {
        let link = result.deepLink
        forwardDeepLink(
            status: result.status,
            isDeferred: link?.isDeferred ?? false,
            mediaSource: link?.mediaSource,
            campaign: link?.campaign,
            deeplinkValue: link?.deeplinkValue
        )
    }

    // Takes plain values because the SDK's deep link classes can't be constructed in tests.
    func forwardDeepLink(
        status: DeepLinkResultStatus,
        isDeferred: Bool,
        mediaSource: String?,
        campaign: String?,
        deeplinkValue: String?
    ) {
        guard status == .found else {
            analytics?.log(message: "AppsFlyer deep link not resolved (status: \(status.rawValue))")
            return
        }
        let name = isDeferred ? "Deferred Deep Link" : "Direct Deep Link"
        let properties: [String: Any] = [
            "provider": "AppsFlyer",
            "campaign": "source=\(mediaSource ?? "");name=\(campaign ?? "");product=\(deeplinkValue ?? "")",
        ]
        // The listener registers before configure(analytics:), so hold a link that arrives in that gap.
        lock.lock()
        if trackOverride == nil, _analytics == nil {
            pendingDeepLinks.append((name, properties))
            lock.unlock()
            return
        }
        lock.unlock()
        emit(name, properties)
    }

    // MARK: - Private

    @discardableResult
    private func registerAndReportPluginInfo() -> AdapterReporter? {
        registerLock.lock()
        defer { registerLock.unlock() }

        lock.lock()
        if isShutDown {
            lock.unlock()
            return nil
        }
        if let existing = reporter {
            lock.unlock()
            return existing
        }
        lock.unlock()

        guard let newReporter = register(self) else { return nil }
        lock.lock()
        if isShutDown {
            lock.unlock()
            unregister(self)
            return nil
        }
        reporter = newReporter
        lock.unlock()
        newReporter.reportPluginInfo(
            plugin: .segment,
            version: Self.pluginVersion,
            additionalParams: ["Segment": "Analytics-Swift", "Platform": "iOS"]
        )
        return newReporter
    }

    private func handle(_ result: ConversionResult) {
        lock.lock()
        let forwardNow = attributionEnabled
        if !forwardNow { pending = result }
        lock.unlock()

        if forwardNow { forward(result) }
    }

    private func forward(_ result: ConversionResult) {
        switch result {
        case .success(let data):
            forwardInstallAttributed(data)
        case .failure(let error):
            analytics?.log(message: "AppsFlyer conversion data failed: \(error)")
        }
    }

    private func forwardInstallAttributed(_ data: [String: Any]) {
        installLock.lock()
        defer { installLock.unlock() }
        guard !userDefaults.bool(forKey: Self.installSentKey) else { return }

        let sent: Bool
        if (data["af_status"] as? String)?.caseInsensitiveCompare("Non-organic") == .orderedSame {
            var properties = data
            properties["provider"] = "AppsFlyer"
            properties["campaign"] = [
                "source": (data["media_source"] as? String) ?? "",
                "name": (data["campaign"] as? String) ?? "",
                "ad_group": (data["adgroup"] as? String) ?? "",
            ]
            properties["media_source"] = nil
            properties["adgroup"] = nil
            sent = emit("Install Attributed", properties)
        } else {
            sent = emit("Organic Install", nil)
        }

        if sent {
            userDefaults.set(true, forKey: Self.installSentKey)
        }
    }

    @discardableResult
    private func emit(_ name: String, _ properties: [String: Any]?) -> Bool {
        if let trackOverride {
            trackOverride(name, properties)
            return true
        }
        guard let analytics else { return false }
        if let properties {
            // analytics.track swallows encoding errors and sends the event without properties.
            do {
                _ = try JSON(properties)
            } catch {
                analytics.log(message: "AppsFlyer failed to encode \(name) properties: \(error)")
                return false
            }
            analytics.track(name: name, properties: properties)
        } else {
            analytics.track(name: name)
        }
        return true
    }

    // al: spec override, original spec required JSON Bool only vs conversation instruction to accept 6.x truthy strings and numbers. Leave until the artifact catches up.
    private static func isTrue(_ value: Any?) -> Bool {
        switch value {
        case let number as NSNumber:
            return number.boolValue
        case let string as String:
            switch string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "1", "yes":
                return true
            default:
                return false
            }
        default:
            return false
        }
    }

    private static func revenue(_ value: Any?) -> NSNumber? {
        switch value {
        case let number as NSNumber:
            // A Swift Bool bridges to NSNumber; `revenue: true` is not a number.
            return CFGetTypeID(number) == CFBooleanGetTypeID() ? nil : number
        case let string as String:
            guard let parsed = Double(string), parsed.isFinite else { return nil }
            return NSNumber(value: parsed)
        default:
            return nil
        }
    }
}
