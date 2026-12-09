import AppsFlyerLib
import Segment
import SegmentAppsFlyeriOS
import SwiftUI
import UIKit

// Filled into Info.plist from examples/SwiftSample/.env through Keys.xcconfig.
private func key(_ name: String) -> String {
    Bundle.main.object(forInfoDictionaryKey: name) as? String ?? ""
}

private let appsFlyerDevKey = key("AF_DEV_KEY")
private let appleAppId = key("APPLE_APP_ID")
private let segmentWriteKey = key("SEGMENT_WRITE_KEY")

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private(set) var analytics: Analytics?
    private var didRunPostStartAutoAPIs = false
    private var didFinishAutoAPIs = false
    private var didReceiveConversionData = false
    private var didLogAutoRunComplete = false

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        AfQALogger.reset()

        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = UIHostingController(rootView: ContentView())
        window.makeKeyAndVisible()
        self.window = window

        guard !appsFlyerDevKey.isEmpty, !appleAppId.isEmpty, !segmentWriteKey.isEmpty else {
            AfQALogger.log("[AF_QA][CONFIG] DEV_KEY missing")
            print("SwiftSample: keys missing. Copy .env.example to .env in examples/SwiftSample, set your keys, and rebuild.")
            return true
        }

        let af = AppsFlyerLib.shared()
        af.isDebug = true
        af.initialize(devKey: appsFlyerDevKey, appId: appleAppId)
        af.handleLaunchOptions(launchOptions)
        af.delegate = self
        af.deepLinkDelegate = self

        let analytics = Analytics(
            configuration: Configuration(writeKey: segmentWriteKey).setTrackedApplicationLifecycleEvents(.all)
        )
        analytics.add(plugin: AppsFlyerDestination())
        self.analytics = analytics

        AfQALogger.log("[AF_QA][getSDKVersion] result: \(af.getSdkVersion())")
        AfQALogger.log("[AF_QA][AUTO_APIS] --- Pre-start auto APIs complete ---")

        // AF 7: ATT + all-true consent once before start (no privacy UI).
        af.registerSessionReadyListener { [weak self] in
            SampleModel.shared.preparePrivacyThen {
                af.start()
                AfQALogger.log("[AF_QA][startSDK] result: SUCCESS")
                guard let self, !self.didRunPostStartAutoAPIs else { return }
                self.didRunPostStartAutoAPIs = true
                self.runPostStartAutoAPIs()
            }
        }

        // CI: `simctl launch … -deepLinkURL <url>` (avoids Open-in-App prompt).
        if let url = Self.launchDeepLinkURL() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                self.openDeepLink(url)
            }
        }

        return true
    }

    func application(
        _ app: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        openDeepLink(url, options: options)
        return true
    }

    func application(
        _ application: UIApplication,
        continue userActivity: NSUserActivity,
        restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void
    ) -> Bool {
        AppsFlyerLib.shared().continue(userActivity, restorationHandler: nil)
        restorationHandler([])
        return true
    }

    private func openDeepLink(_ url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) {
        let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first(where: { $0.name == "deep_link_value" })?
            .value ?? ""
        AfQALogger.log("[AF_QA][openURL] deep_link_value=\(value) url=\(url.absoluteString)")
        AppsFlyerLib.shared().handleOpen(url, options: options)
    }

    private func runPostStartAutoAPIs() {
        let af = AppsFlyerLib.shared()
        AfQALogger.log("[AF_QA][getSDKVersion] result: \(af.getSdkVersion())")
        AfQALogger.log("[AF_QA][getAppsFlyerUID] result: \(af.getAppsFlyerUID())")
        AfQALogger.log("[AF_QA][AUTO_APIS] --- Post-start auto APIs complete ---")

        analytics?.track(name: "af_demo_launch", properties: ["platform": "ios"])
        AfQALogger.log("[AF_QA][logEvent(af_demo_launch)] result: true")

        analytics?.track(name: "af_purchase", properties: ["revenue": 9.99, "currency": "USD"])
        AfQALogger.log("[AF_QA][logEvent: af_purchase sent] result: success")

        analytics?.track(name: "af_content_view", properties: ["af_content_id": "sku_1"])
        AfQALogger.log("[AF_QA][logEvent: af_content_view sent] result: success")

        analytics?.track(
            name: "af_qa_custom_purchase",
            properties: [
                "af_revenue": 19.99,
                "af_currency": "USD",
                "af_content_id": "sku_42",
                "is_promo": true,
                "metadata": ["campaign": "rc_e2e", "tier": "gold"],
            ]
        )
        AfQALogger.log(
            "[AF_QA][logEvent] name=af_qa_custom_purchase params={af_revenue:19.99,af_currency:USD,af_content_id:sku_42,is_promo:true,metadata:{campaign:rc_e2e,tier:gold}}"
        )

        didFinishAutoAPIs = true
        logAutoRunCompleteIfReady()
    }

    private func logAutoRunCompleteIfReady() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.didFinishAutoAPIs, self.didReceiveConversionData, !self.didLogAutoRunComplete else { return }
            self.didLogAutoRunComplete = true
            AfQALogger.log("[AF_QA][AUTO_APIS] --- Auto run complete ---")
        }
    }

    private static func launchDeepLinkURL() -> URL? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-deepLinkURL"), args.index(after: idx) < args.endIndex else {
            return nil
        }
        return URL(string: args[args.index(after: idx)])
    }

}

extension AppDelegate: AppsFlyerLibDelegate {
    func onConversionDataSuccess(_ conversionInfo: [AnyHashable: Any]) {
        let firstLaunch: Bool = {
            if let value = conversionInfo["is_first_launch"] as? Bool { return value }
            if let value = conversionInfo["is_first_launch"] as? NSNumber { return value.boolValue }
            return false
        }()
        AfQALogger.log("[AF_QA][CALLBACK][onInstallConversionData] received: {is_first_launch=\(firstLaunch), \(conversionInfo)}")
        DispatchQueue.main.async {
            SampleModel.shared.applyConversionData(conversionInfo)
            self.didReceiveConversionData = true
            self.logAutoRunCompleteIfReady()
        }
    }

    func onConversionDataFail(_ error: Error) {
        AfQALogger.log("[AF_QA][CALLBACK][onInstallConversionData] error: \(error.localizedDescription)")
        DispatchQueue.main.async {
            SampleModel.shared.applyConversionData(["error": error.localizedDescription])
            self.didReceiveConversionData = true
            self.logAutoRunCompleteIfReady()
        }
    }
}

extension AppDelegate: AppsFlyerDeepLinkDelegate {
    func didResolveDeepLink(_ result: DeepLinkResult) {
        var thin: [String: Any] = ["status": Self.statusLabel(result.status)]
        if let value = result.deepLink?.deeplinkValue {
            thin["deeplinkValue"] = value
        }
        if let clickEvent = result.deepLink?.clickEvent {
            thin["clickEvent"] = clickEvent
        }
        let summary = prettyJSON(thin)
        let value = result.deepLink?.deeplinkValue
            ?? (result.deepLink?.clickEvent["deep_link_value"] as? String)
            ?? ""
        AfQALogger.log(
            "[AF_QA][CALLBACK][onDeepLinking] received: status=Status.\(Self.statusLabel(result.status)), deepLinkValue=\(value)"
        )

        let shouldPresentSheet = result.status == .found && result.deepLink != nil
        DispatchQueue.main.async {
            SampleModel.shared.deeplinkText = summary.isEmpty ? "No deeplink yet" : summary
            if shouldPresentSheet, !summary.isEmpty {
                SampleModel.shared.deeplinkSheetText = summary
            }
        }
    }
}

private extension AppDelegate {
    static func statusLabel(_ status: DeepLinkResultStatus) -> String {
        switch status {
        case .notFound: return "NOT_FOUND"
        case .found: return "FOUND"
        case .failure: return "ERROR"
        @unknown default: return "UNKNOWN"
        }
    }
}
