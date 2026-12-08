import AppsFlyerLib
import AppTrackingTransparency
import Combine
import Foundation
import Segment
import UIKit

func prettyJSON(_ object: Any) -> String {
    if JSONSerialization.isValidJSONObject(object),
       let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
        return text
    }
    return String(describing: object)
}

final class SampleModel: ObservableObject {
    static let shared = SampleModel()

    @Published var conversionText = "Waiting for conversion data…"
    @Published var deeplinkText = "No deeplink yet"
    @Published var deeplinkSheetText: String?

    var analytics: Analytics? { (UIApplication.shared.delegate as? AppDelegate)?.analytics }

    func applyConversionData(_ info: [AnyHashable: Any]) {
        var jsonSafe: [String: Any] = [:]
        for (key, value) in info { jsonSafe[String(describing: key)] = value }
        conversionText = prettyJSON(jsonSafe)
    }

    /// ATT (device only) + all-true consent, then invoke completion (before `start()`).
    func preparePrivacyThen(_ completion: @escaping () -> Void) {
        let finish = {
            let consent = AppsFlyerConsent(
                isUserSubjectToGDPR: true as NSNumber,
                hasConsentForDataUsage: true as NSNumber,
                hasConsentForAdsPersonalization: true as NSNumber,
                hasConsentForAdStorage: true as NSNumber
            )
            AppsFlyerLib.shared().setConsentData(consent)
            completion()
        }

        // al: simulator has no dismissible ATT prompt in headless e2e; skip the dialog there
        #if targetEnvironment(simulator)
        finish()
        #else
        if ATTrackingManager.trackingAuthorizationStatus == .notDetermined {
            ATTrackingManager.requestTrackingAuthorization { _ in
                DispatchQueue.main.async(execute: finish)
            }
        } else {
            finish()
        }
        #endif
    }
}
