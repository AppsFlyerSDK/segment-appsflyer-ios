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
    public weak var analytics: Analytics?

    private let register: (AdapterListener) -> AdapterReporter?
    private let unregister: (AdapterListener) -> Void
    private let userDefaults: UserDefaults
    private let trackOverride: ((String, [String: Any]?) -> Void)?

    // Guards the state below. Segment and reporter calls happen outside it.
    private let lock = NSLock()
    private var reporter: AdapterReporter?
    private var registrationRetried = false
    private var isShutDown = false
    private var settingsResolved = false
    private var attributionEnabled = false
    private var pending: ConversionResult?

    // Serializes the sent-once check, the Install Attributed track, and the flag write.
    private let installLock = NSLock()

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
        let needsRetry = type == .initial && !registrationRetried && reporter == nil
        if type == .initial { registrationRetried = true }
        var held: ConversionResult?
        // On an offline first launch Segment delivers its built-in defaults, which have no AppsFlyer entry.
        // Keep holding until settings that include this integration arrive.
        if !settingsResolved, let integration {
            settingsResolved = true
            attributionEnabled = Self.isTrue(integration["trackAttributionData"])
            held = attributionEnabled ? pending : nil
            pending = nil
        }
        lock.unlock()

        if needsRetry { registerAndReportPluginInfo() }
        if let held { forward(held) }
    }

    // Segment gives a re-added instance a refresh, not an initial update, so a destination that was shut down
    // registers again here.
    public func configure(analytics: Analytics) {
        self.analytics = analytics
        apply { $0.configure(analytics: analytics) }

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
        lock.unlock()
        unregister(self)
    }

    public func identify(event: IdentifyEvent) -> IdentifyEvent? { event }

    public func track(event: TrackEvent) -> TrackEvent? {
        guard !Self.filteredEvents.contains(event.event) else { return nil }

        var values = event.properties?.dictionaryValue ?? [:]
        if let revenue = Self.revenue(values["revenue"]) {
            values["af_revenue"] = revenue
            values["af_currency"] = (values["currency"] as? String) ?? "USD"
        }

        lock.lock()
        let reporter = reporter
        lock.unlock()
        reporter?.reportEvent(name: event.event, values: values)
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
        emit(isDeferred ? "Deferred Deep Link" : "Direct Deep Link", [
            "provider": "AppsFlyer",
            "campaign": "source=\(mediaSource ?? "");name=\(campaign ?? "");product=\(deeplinkValue ?? "")",
        ])
    }

    // MARK: - Private

    private func registerAndReportPluginInfo() {
        guard let newReporter = register(self) else { return }
        lock.lock()
        if isShutDown {
            lock.unlock()
            unregister(self)
            return
        }
        reporter = newReporter
        lock.unlock()
        newReporter.reportPluginInfo(
            plugin: .segment,
            version: Self.pluginVersion,
            additionalParams: ["Segment": "Analytics-Swift", "Platform": "iOS"]
        )
    }

    private func handle(_ result: ConversionResult) {
        lock.lock()
        let forwardNow = settingsResolved && attributionEnabled
        if !settingsResolved { pending = result }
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

        var properties = data
        properties["provider"] = "AppsFlyer"
        properties["campaign"] = [
            "source": (data["media_source"] as? String) ?? "",
            "name": (data["campaign"] as? String) ?? "",
            "ad_group": (data["adgroup"] as? String) ?? "",
        ]
        properties["media_source"] = nil
        properties["adgroup"] = nil

        if emit("Install Attributed", properties) {
            userDefaults.set(true, forKey: Self.installSentKey)
        }
    }

    @discardableResult
    private func emit(_ name: String, _ properties: [String: Any]) -> Bool {
        if let trackOverride {
            trackOverride(name, properties)
            return true
        }
        guard let analytics else { return false }
        analytics.track(name: name, properties: properties)
        return true
    }

    private static func isTrue(_ value: Any?) -> Bool {
        // Segment decodes JSON numbers as NSDecimalNumber, and a bare `as? Bool` would accept 0 and 1.
        !(value is NSDecimalNumber) && (value as? Bool) == true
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
