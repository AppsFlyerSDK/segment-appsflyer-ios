import AppsFlyerLib
import Segment
import XCTest
@testable import SegmentAppsFlyeriOS

final class AppsFlyerDestinationTests: XCTestCase {
    private let installKey = "AF_Install_Attr_Sent"
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var reporter: FakeReporter!
    private var registerCount = 0
    private var registeredListener: AnyObject?
    private var unregisteredListener: AnyObject?
    private var tracked: [(name: String, properties: [String: Any]?)] = []

    override func setUp() {
        super.setUp()
        suiteName = "AppsFlyerDestinationTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        reporter = FakeReporter()
        registerCount = 0
        registeredListener = nil
        unregisteredListener = nil
        tracked = []
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    // MARK: - Helpers

    /// `reporters` are handed out per registration attempt; attempts past the end get nil (SDK stopped).
    private func makeDestination(reporters: [FakeReporter?]? = nil) -> AppsFlyerDestination {
        let available = reporters ?? [reporter]
        return AppsFlyerDestination(
            register: { [unowned self] listener in
                let index = registerCount
                registerCount += 1
                registeredListener = listener
                return index < available.count ? available[index] : nil
            },
            unregister: { [unowned self] listener in unregisteredListener = listener },
            userDefaults: defaults,
            track: { [unowned self] name, properties in tracked.append((name, properties)) }
        )
    }

    private func settings(trackAttributionData: Any?) -> Settings {
        var appsFlyer: [String: Any] = ["appsFlyerDevKey": "ignored", "appleAppID": "ignored"]
        if let trackAttributionData { appsFlyer["trackAttributionData"] = trackAttributionData }
        return decodeSettings(["AppsFlyer": appsFlyer])
    }

    /// The shape Segment delivers on an offline first launch: no AppsFlyer entry.
    private func defaultSegmentSettings() -> Settings {
        decodeSettings(["Segment.io": ["apiKey": "write-key"]])
    }

    private func decodeSettings(_ integrations: [String: Any]) -> Settings {
        let data = try! JSONSerialization.data(withJSONObject: ["integrations": integrations])
        return try! JSONDecoder().decode(Settings.self, from: data)
    }

    private func deliverInitial(_ destination: AppsFlyerDestination, trackAttributionData: Any? = true) {
        destination.update(settings: settings(trackAttributionData: trackAttributionData), type: .initial)
    }

    private let conversion: [String: Any] = [
        "media_source": "facebook",
        "campaign": "summer",
        "adgroup": "group-1",
        "af_status": "Non-organic",
        "is_first_launch": true,
    ]

    private func trackEvent(_ name: String, _ properties: [String: Any]?) -> TrackEvent {
        TrackEvent(event: name, properties: properties.map { try! JSON($0) })
    }

    private func assertEqual(_ actual: [String: Any]?, _ expected: [String: Any], file: StaticString = #filePath, line: UInt = #line) {
        guard let actual else { return XCTFail("nil properties", file: file, line: line) }
        XCTAssertTrue(NSDictionary(dictionary: actual).isEqual(to: expected), "\(actual) != \(expected)", file: file, line: line)
    }

    private func names(_ events: [(name: String, properties: [String: Any]?)]) -> [String] { events.map(\.name) }

    // MARK: - Registration and plugin info

    func test_noSdkOwnership() {
        let sdk = AppsFlyerLib.shared()
        let before = (sdk.appsFlyerDevKey, sdk.appleAppID, sdk.delegate, sdk.deepLinkDelegate, sdk.customerUserID, sdk.currencyCode,
                      sdk.customData.map { NSDictionary(dictionary: $0) })

        let destination = AppsFlyerDestination()
        deliverInitial(destination)
        let traits = try! JSON(["email": "a@b.com", "firstName": "Dana", "currencyCode": "EUR"])
        _ = destination.identify(event: IdentifyEvent(userId: "u1", traits: traits))
        _ = destination.track(event: trackEvent("Purchase", ["revenue": 1]))
        destination.shutdown()

        XCTAssertEqual(sdk.appsFlyerDevKey, before.0)
        XCTAssertEqual(sdk.appleAppID, before.1)
        XCTAssertTrue(sdk.delegate === before.2)
        XCTAssertTrue(sdk.deepLinkDelegate === before.3)
        XCTAssertEqual(sdk.customerUserID, before.4)
        XCTAssertEqual(sdk.currencyCode, before.5)
        XCTAssertEqual(sdk.customData.map { NSDictionary(dictionary: $0) }, before.6)
    }

    func test_pluginInfoOnceAtCreation() {
        let destination = makeDestination()
        XCTAssertEqual(registerCount, 1)
        XCTAssertTrue(registeredListener === destination)

        deliverInitial(destination)
        deliverInitial(destination)

        XCTAssertEqual(reporter.pluginInfos.count, 1)
        let info = reporter.pluginInfos[0]
        XCTAssertTrue(info.plugin == .segment)
        let version: String = AppsFlyerDestination.version()
        XCTAssertEqual(info.version, version)
        XCTAssertNotNil(version.range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression), version)
        XCTAssertEqual(info.additionalParams, ["Segment": "Analytics-Swift", "Platform": "iOS"])
    }

    func test_registerRetryAtFirstSettings() {
        let destination = makeDestination(reporters: [nil, reporter])
        XCTAssertEqual(registerCount, 1)
        XCTAssertEqual(reporter.pluginInfos.count, 0)

        deliverInitial(destination)
        deliverInitial(destination)

        XCTAssertEqual(registerCount, 2)
        XCTAssertEqual(reporter.pluginInfos.count, 1)
    }

    func test_stoppedSdkDropsEvents() {
        let destination = makeDestination(reporters: [nil, nil])
        deliverInitial(destination)

        let result = destination.track(event: trackEvent("Purchase", ["revenue": 5]))
        deliverInitial(destination)

        XCTAssertNotNil(result)
        XCTAssertEqual(registerCount, 2)
    }

    func test_shutdownUnregisters() {
        let destination = makeDestination()

        destination.shutdown()
        _ = destination.track(event: trackEvent("Purchase", ["revenue": 5]))

        XCTAssertTrue(unregisteredListener === destination)
        XCTAssertTrue(reporter.events.isEmpty)
    }

    func test_readdAfterShutdownRegistersAgain() {
        let second = FakeReporter()
        let destination = makeDestination(reporters: [reporter, second])
        let analytics = Analytics(configuration: Configuration(writeKey: "test-key"))

        destination.configure(analytics: analytics)
        XCTAssertEqual(registerCount, 1)
        destination.shutdown()
        destination.configure(analytics: analytics)
        _ = destination.track(event: trackEvent("Purchase", ["revenue": 5]))

        XCTAssertEqual(registerCount, 2)
        XCTAssertEqual(second.pluginInfos.count, 1)
        XCTAssertEqual(second.events.map(\.name), ["Purchase"])
    }

    // MARK: - Conversion data

    func test_installAttributedWhenEnabled() {
        let destination = makeDestination()
        deliverInitial(destination)

        destination.onConversionDataReady(data: conversion)

        XCTAssertEqual(names(tracked), ["Install Attributed"])
        assertEqual(tracked[0].properties, [
            "provider": "AppsFlyer",
            "campaign": ["source": "facebook", "name": "summer", "ad_group": "group-1"],
            "af_status": "Non-organic",
            "is_first_launch": true,
        ])
        XCTAssertTrue(defaults.bool(forKey: installKey))
    }

    func test_installAttributedSentOnce() {
        let destination = makeDestination()
        deliverInitial(destination)

        destination.onConversionDataReady(data: conversion)
        destination.onConversionDataReady(data: conversion)

        XCTAssertEqual(names(tracked), ["Install Attributed"])
    }

    func test_installAttributedSkippedAfter6x() {
        defaults.set(true, forKey: installKey)
        let destination = makeDestination()
        deliverInitial(destination)

        destination.onConversionDataReady(data: conversion)

        XCTAssertTrue(tracked.isEmpty)
    }

    func test_organicSendsInstallAttributed() {
        let destination = makeDestination()
        deliverInitial(destination)

        destination.onConversionDataReady(data: ["af_status": "Organic", "is_first_launch": true])

        XCTAssertEqual(names(tracked), ["Install Attributed"])
        assertEqual(tracked[0].properties, [
            "provider": "AppsFlyer",
            "campaign": ["source": "", "name": "", "ad_group": ""],
            "af_status": "Organic",
            "is_first_launch": true,
        ])
    }

    func test_attributionOffNoEvent() {
        let destination = makeDestination()
        deliverInitial(destination, trackAttributionData: false)

        destination.onConversionDataReady(data: conversion)

        XCTAssertTrue(tracked.isEmpty)
        XCTAssertFalse(defaults.bool(forKey: installKey))
    }

    func test_pendingFlushWhenEnabled() {
        let destination = makeDestination()
        destination.onConversionDataReady(data: conversion)
        XCTAssertTrue(tracked.isEmpty)

        deliverInitial(destination)

        XCTAssertEqual(names(tracked), ["Install Attributed"])
    }

    func test_pendingClearedWhenDisabled() {
        let destination = makeDestination()
        destination.onConversionDataReady(data: conversion)

        deliverInitial(destination, trackAttributionData: false)
        destination.update(settings: settings(trackAttributionData: true), type: .refresh)
        deliverInitial(destination, trackAttributionData: true)

        XCTAssertTrue(tracked.isEmpty)
        XCTAssertFalse(defaults.bool(forKey: installKey))
    }

    func test_pendingLatestWins() {
        let destination = makeDestination()
        destination.onConversionDataReady(data: conversion)
        destination.onConversionDataFailed(error: NSError(domain: "af", code: 1))

        deliverInitial(destination)

        XCTAssertTrue(tracked.isEmpty)
        XCTAssertFalse(defaults.bool(forKey: installKey))
    }

    func test_defaultSettingsKeepHolding() {
        let destination = makeDestination(reporters: [nil, reporter])
        destination.onConversionDataReady(data: conversion)

        destination.update(settings: defaultSegmentSettings(), type: .initial)
        XCTAssertTrue(tracked.isEmpty)
        XCTAssertEqual(registerCount, 2)

        destination.update(settings: settings(trackAttributionData: true), type: .refresh)
        XCTAssertEqual(names(tracked), ["Install Attributed"])
        XCTAssertEqual(registerCount, 2)
    }

    func test_installFlagNotSetWithoutAnalytics() {
        let destination = AppsFlyerDestination(register: { _ in self.reporter }, unregister: { _ in },
                                               userDefaults: defaults, track: nil)
        deliverInitial(destination)

        destination.onConversionDataReady(data: conversion)

        XCTAssertFalse(defaults.bool(forKey: installKey))
    }

    func test_refreshDoesNotChangeFlag() {
        let destination = makeDestination()
        deliverInitial(destination, trackAttributionData: false)
        destination.update(settings: settings(trackAttributionData: true), type: .refresh)

        destination.onConversionDataReady(data: conversion)

        XCTAssertTrue(tracked.isEmpty)
    }

    func test_missingFlagMeansOff() {
        for value: Any? in [nil, "true", 1, NSNull()] {
            tracked = []
            let destination = makeDestination()
            deliverInitial(destination, trackAttributionData: value)

            destination.onConversionDataReady(data: conversion)

            XCTAssertTrue(tracked.isEmpty, "value: \(String(describing: value))")
        }
    }

    func test_conversionFailureNoEvent() {
        let destination = makeDestination()
        deliverInitial(destination)

        destination.onConversionDataFailed(error: NSError(domain: "af", code: 2))

        XCTAssertTrue(tracked.isEmpty)
        XCTAssertFalse(defaults.bool(forKey: installKey))
    }

    // MARK: - Deep links

    func test_deferredDeepLinkEvent() {
        let destination = makeDestination()
        // Before settings, and with the setting off afterwards: deep links are never gated.
        destination.forwardDeepLink(status: .found, isDeferred: true, mediaSource: "email", campaign: "winter", deeplinkValue: "shoes")
        deliverInitial(destination, trackAttributionData: false)
        destination.forwardDeepLink(status: .found, isDeferred: true, mediaSource: "email", campaign: "winter", deeplinkValue: "shoes")

        XCTAssertEqual(names(tracked), ["Deferred Deep Link", "Deferred Deep Link"])
        for event in tracked {
            XCTAssertEqual(event.properties?["provider"] as? String, "AppsFlyer")
            let campaign = event.properties?["campaign"] as? String
            XCTAssertEqual(Set(campaign?.split(separator: ";").map(String.init) ?? []),
                           ["source=email", "name=winter", "product=shoes"])
        }
    }

    func test_directDeepLinkEvent() {
        let destination = makeDestination()
        deliverInitial(destination)

        destination.forwardDeepLink(status: .found, isDeferred: false, mediaSource: "sms", campaign: "spring", deeplinkValue: "hats")

        XCTAssertEqual(names(tracked), ["Direct Deep Link"])
        XCTAssertEqual(tracked[0].properties?["provider"] as? String, "AppsFlyer")
        let campaign = tracked[0].properties?["campaign"] as? String
        XCTAssertEqual(Set(campaign?.split(separator: ";").map(String.init) ?? []),
                       ["source=sms", "name=spring", "product=hats"])
    }

    func test_deepLinkNotFoundOrFailureNoEvent() {
        let destination = makeDestination()
        deliverInitial(destination)

        destination.forwardDeepLink(status: .notFound, isDeferred: false, mediaSource: nil, campaign: nil, deeplinkValue: nil)
        destination.forwardDeepLink(status: .failure, isDeferred: true, mediaSource: nil, campaign: nil, deeplinkValue: nil)

        XCTAssertTrue(tracked.isEmpty)
    }

    func test_deepLinkMissingFields() {
        let destination = makeDestination()

        destination.forwardDeepLink(status: .found, isDeferred: false, mediaSource: nil, campaign: nil, deeplinkValue: nil)

        let campaign = tracked.first?.properties?["campaign"] as? String
        XCTAssertEqual(Set(campaign?.split(separator: ";").map(String.init) ?? []), ["source=", "name=", "product="])
    }

    // MARK: - Track

    func test_trackRevenueAndCurrency() {
        let destination = makeDestination()

        _ = destination.track(event: trackEvent("Purchase", ["revenue": 10.1, "currency": "ILS", "sku": "A1"]))

        XCTAssertEqual(reporter.events.count, 1)
        XCTAssertEqual(reporter.events[0].name, "Purchase")
        let values = reporter.events[0].values
        XCTAssertEqual((values?["af_revenue"] as? NSNumber)?.doubleValue ?? 0, 10.1, accuracy: 0.0001)
        XCTAssertEqual(values?["af_currency"] as? String, "ILS")
        XCTAssertEqual((values?["revenue"] as? NSNumber)?.doubleValue ?? 0, 10.1, accuracy: 0.0001)
        XCTAssertEqual(values?["currency"] as? String, "ILS")
        XCTAssertEqual(values?["sku"] as? String, "A1")
    }

    func test_trackRevenueStringDefaultCurrency() {
        let destination = makeDestination()

        _ = destination.track(event: trackEvent("Purchase", ["revenue": "12.5"]))

        let values = reporter.events[0].values
        XCTAssertEqual((values?["af_revenue"] as? NSNumber)?.doubleValue, 12.5)
        XCTAssertEqual(values?["af_currency"] as? String, "USD")
        XCTAssertEqual(values?["revenue"] as? String, "12.5")
    }

    func test_trackRevenueNotNumeric() {
        let destination = makeDestination()

        for revenue: Any in ["abc", "nan", "inf", true] {
            _ = destination.track(event: trackEvent("Purchase", ["revenue": revenue, "currency": "EUR"]))
        }

        XCTAssertEqual(reporter.events.count, 4)
        for event in reporter.events {
            XCTAssertNil(event.values?["af_revenue"])
            XCTAssertNil(event.values?["af_currency"])
        }
    }

    func test_trackWithoutRevenue() {
        let destination = makeDestination()

        _ = destination.track(event: trackEvent("Viewed", ["sku": "A1", "currency": "ILS"]))

        assertEqual(reporter.events[0].values, ["sku": "A1", "currency": "ILS"])
    }

    func test_trackWithoutProperties() {
        let destination = makeDestination()

        _ = destination.track(event: trackEvent("Viewed", nil))

        XCTAssertEqual(reporter.events.count, 1)
        XCTAssertEqual(reporter.events[0].name, "Viewed")
        XCTAssertEqual(reporter.events[0].values?.count, 0)
    }

    func test_trackFilteredNames() {
        let destination = makeDestination()
        let filtered = [
            "Install Attributed", "Organic Install", "Deep Link Opened", "Direct Deep Link",
            "Deferred Deep Link", "Application Backgrounded", "Application Opened", "Application Foregrounded",
        ]

        for name in filtered {
            XCTAssertNil(destination.track(event: trackEvent(name, ["revenue": 1])))
        }

        XCTAssertTrue(reporter.events.isEmpty)
    }

    // MARK: - Identify

    func test_identifyWritesNothing() {
        let sdk = AppsFlyerLib.shared()
        let before = (sdk.customerUserID, sdk.currencyCode, sdk.customData.map { NSDictionary(dictionary: $0) })
        let destination = makeDestination()
        let traits = try! JSON(["email": "a@b.com", "currencyCode": "EUR", "firstName": "Dana"])
        let event = IdentifyEvent(userId: "user-1", traits: traits)

        let result = destination.identify(event: event)

        XCTAssertEqual(result?.userId, "user-1")
        XCTAssertTrue(reporter.events.isEmpty)
        XCTAssertEqual(sdk.customerUserID, before.0)
        XCTAssertEqual(sdk.currencyCode, before.1)
        XCTAssertEqual(sdk.customData.map { NSDictionary(dictionary: $0) }, before.2)
    }
}
