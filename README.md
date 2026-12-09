<img src="https://massets.appsflyer.com/wp-content/uploads/2018/06/20092440/static-ziv_1TP.png"  width="400" > 

# AppsFlyer integration for Segment.

## This is a Segment wrapper for AppsFlyer SDK that is built with iOS SDK v7.1.0.

[![CI](https://github.com/AppsFlyerSDK/segment-appsflyer-ios/actions/workflows/ci.yml/badge.svg)](https://github.com/AppsFlyerSDK/segment-appsflyer-ios/actions/workflows/ci.yml)

----------
🛠 In order for us to provide optimal support, please contact AppsFlyer support through the Customer Assistant Chatbot for assistance with troubleshooting issues or product guidance. </br>
To do so, please follow [this article](https://support.appsflyer.com/hc/en-us/articles/23583984402193-Using-the-Customer-Assistant-Chatbot)

----------


## Table of contents

- [Breaking changes in 7.x](#breaking-changes)
- [Installation](#installation)
- [Usage](#usage)
  - [Setup rules](#setup-rules)
  - [Optional host setup](#optional-host-setup)
- [What the destination does](#what-it-does)
  - [Tracked events](#tracked-events)
  - [Install Attributed and Organic Install events](#install_attributed)
  - [Deep link events](#deep-link-events)
  - [What the destination never does](#never-does)
  - [Segment dashboard settings](#dashboard)
- [Get conversion data in your app](#getconversiondata)
- [Unified deep linking in your app](#DDL)
- [Additional AppsFlyer SDK setup](#additional_setup)
- [Send consent for DMA compliance](#dma_support)
- [Migration from 6.x](#migration)
  - [API replacements](#migration-api)
  - [Behavior changes](#migration-behavior)
- [Known limitations](#known-limitations)
- [Examples](#examples)


## <a id="breaking-changes"></a>Breaking changes in 7.x

Version 7.1.0 rebuilds the integration as a Segment Analytics-Swift destination. The destination only bridges data between Segment and AppsFlyer. Your app owns the AppsFlyer SDK: you set the dev key and app ID, you set the delegates, and you start the SDK.

This breaks the 6.x integration. Read [Migration from 6.x](#migration) before you upgrade.


## <a id="installation"></a>Installation

The package is available through Swift Package Manager only.

**Requirements**

- iOS 13+ or tvOS 13+
- Segment [Analytics-Swift](https://github.com/segmentio/analytics-swift) 1.9.4 or a later 1.x release
- AppsFlyerFramework at the SDK version in the title above (the package pulls it in automatically)

**Xcode**

Go to **File** > **Add Package Dependencies...**, enter `https://github.com/AppsFlyerSDK/segment-appsflyer-ios` as the package URL, and add the `segment-appsflyer-ios` product to your app target.

**Package.swift**

Add the dependency:

```swift
.package(url: "https://github.com/AppsFlyerSDK/segment-appsflyer-ios.git", exact: "7.1.0")
```

Add the product to your target:

```swift
.product(name: "segment-appsflyer-ios", package: "segment-appsflyer-ios")
```

Then import the module:

```swift
import SegmentAppsFlyeriOS
```


## <a id="usage"></a>Usage

Your app configures and starts AppsFlyer. The destination listens to the SDK and reports to it, and it never changes the SDK configuration. Add this to `application(_:didFinishLaunchingWithOptions:)`:

```swift
import UIKit
import AppsFlyerLib
import Segment
import SegmentAppsFlyeriOS

class AppDelegate: UIResponder, UIApplicationDelegate {
    var analytics: Analytics?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let af = AppsFlyerLib.shared()
        af.initialize(devKey: "AF_DEV_KEY", appId: "APPLE_APP_ID")
        af.handleLaunchOptions(launchOptions)
        // Set af.delegate / af.deepLinkDelegate here if you want them, before you create the destination.

        analytics = Analytics(configuration: Configuration(writeKey: "SEGMENT_WRITE_KEY").setTrackedApplicationLifecycleEvents(.all))
        analytics?.add(plugin: AppsFlyerDestination())

        af.registerSessionReadyListener { af.start() }
        return true
    }
}
```

### <a id="setup-rules"></a>Setup rules

- Add the destination at launch, before AppsFlyer starts. The destination registers with the AppsFlyer SDK when you create it, and the SDK never replays earlier results to a late listener.
- Set `AppsFlyerLib.shared().delegate` and `AppsFlyerLib.shared().deepLinkDelegate` before you create the destination. Registering can trigger the deferred deep link, and a `deepLinkDelegate` set afterward misses it.
- Start AppsFlyer yourself. The destination doesn't call `start()` and doesn't react to app lifecycle notifications.

### <a id="optional-host-setup"></a>Optional host setup

Everything else on the AppsFlyer SDK stays in your app: debug logs, ATT handling, OneLink settings, and consent. See [Additional AppsFlyer SDK setup](#additional_setup) and [Send consent for DMA compliance](#dma_support).


## <a id="what-it-does"></a>What the destination does

### <a id="tracked-events"></a>Tracked events

Segment `track` events go to AppsFlyer as in-app events with the same name and properties.

The destination doesn't send these event names to AppsFlyer:

- `Install Attributed`
- `Organic Install`
- `Deep Link Opened`
- `Direct Deep Link`
- `Deferred Deep Link`
- `Application Backgrounded`
- `Application Opened`
- `Application Foregrounded`

Revenue mapping:

- If the properties hold both a `revenue` value (a number other than a boolean, or a string that parses as a finite number) and a string `currency` value, the destination maps them to `af_revenue` and `af_currency` and removes the original `revenue` and `currency` keys.
- If `revenue` doesn't parse as a finite number, or if `currency` isn't a string, the destination adds neither `af_revenue` nor `af_currency` and leaves the properties unchanged.
- Without a `revenue` value, the properties go through unchanged.

For example, `analytics.track(name: "Purchase", properties: ["revenue": 10.1, "currency": "ILS"])` reaches AppsFlyer as `Purchase` with `af_revenue: 10.1` and `af_currency: "ILS"`.

### <a id="install_attributed"></a>Install Attributed and Organic Install events

When AppsFlyer returns conversion data, the destination sends a Segment event:

- `Install Attributed` when `af_status` is `Non-organic`, with the payload below.
- `Organic Install` (no properties) for organic installs.

Rules:

- It only sends the event when **Track Attribution Data** is on in the Segment dashboard for the AppsFlyer destination.
- It sends one install attribution event per app install. If the 6.x destination already sent it, the destination doesn't send it again.
- If conversion data arrives before **Track Attribution Data** is enabled in Segment settings, the destination holds the latest result and forwards it if settings later enable it.
- A conversion failure writes a log line. It sends no event.

Payload:

- `provider`: always `AppsFlyer`.
- `campaign`: an object with `source` (the `media_source` value), `name` (the `campaign` value), and `ad_group` (the `adgroup` value). A missing value becomes an empty string.
- Every other conversion field, copied as is.
- `media_source` and `adgroup` aren't sent as top-level keys, and the original `campaign` value is replaced by the object above.

### <a id="deep-link-events"></a>Deep link events

When AppsFlyer resolves a deep link with the status found, the destination sends a Segment event:

- `Deferred Deep Link` for a deferred deep link.
- `Direct Deep Link` for a direct deep link.

The destination sends these events whether or not **Track Attribution Data** is on, and whether or not Segment settings have arrived. A result with the status not found, or a failure, writes a log line and sends no event.

Payload:

- `provider`: always `AppsFlyer`.
- `campaign`: a string in the form `source=<media source>;name=<campaign>;product=<deep link value>`. A missing value becomes an empty string.

### <a id="never-does"></a>What the destination never does

- It doesn't set the dev key, app ID, debug mode, conversion delegate, or deep link delegate.
- It doesn't start the SDK or react to app lifecycle notifications.
- It doesn't write anything to AppsFlyer on `identify`: no customer user ID, no SDK currency, no custom data.

When the destination registers, it reports plugin info to AppsFlyer once: plugin Segment, the plugin version (the same as the SDK version), and the additional params `Segment: Analytics-Swift` and `Platform: iOS`. When you remove the destination with `analytics.remove(plugin:)`, it unregisters from AppsFlyer.

### <a id="dashboard"></a>Segment dashboard settings

The destination reads one setting, **Track Attribution Data**, on every settings update Segment delivers that includes the AppsFlyer destination. Segment's built-in defaults on an offline first launch don't include an AppsFlyer entry, so the destination keeps holding conversion data until settings enable it. Truthy boolean, numeric, and string values (`true`, `1`, `"true"`, `"1"`, `"yes"`) count as on; missing or other values count as off. The destination ignores the dev key and Apple app ID fields in the dashboard. Set both in your app with `initialize(devKey:appId:)`.


## <a id="getconversiondata"></a>Get conversion data in your app

The destination takes no delegate slot, so your app keeps full control of `AppsFlyerLibDelegate`. Set it before you create the destination:

```swift
class AppDelegate: UIResponder, UIApplicationDelegate, AppsFlyerLibDelegate {

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let af = AppsFlyerLib.shared()
        af.initialize(devKey: "AF_DEV_KEY", appId: "APPLE_APP_ID")
        af.handleLaunchOptions(launchOptions)
        af.delegate = self   // before you create the destination
        // ...
        return true
    }

    func onConversionDataSuccess(_ conversionInfo: [AnyHashable: Any]) {
        guard let isFirstLaunch = conversionInfo["is_first_launch"] as? Bool, isFirstLaunch,
              let status = conversionInfo["af_status"] as? String else { return }
        if status == "Non-organic" {
            let mediaSource = conversionInfo["media_source"] ?? ""
            let campaign = conversionInfo["campaign"] ?? ""
            print("Non-organic install. Media source: \(mediaSource) Campaign: \(campaign)")
        } else {
            print("Organic install")
        }
    }

    func onConversionDataFail(_ error: Error) {
        print(error)
    }
}
```

Your delegate and the destination both receive each result. To get `Install Attributed` in Segment, turn on **Track Attribution Data** in the dashboard.


## <a id="DDL"></a>Unified deep linking in your app

Set your `AppsFlyerDeepLinkDelegate` before you create the destination, so it receives the deferred deep link:

```swift
AppsFlyerLib.shared().deepLinkDelegate = self   // before you create the destination

extension AppDelegate: AppsFlyerDeepLinkDelegate {
    func didResolveDeepLink(_ result: DeepLinkResult) {
        print(result)
    }
}
```

The destination also sees each result and sends the `Direct Deep Link` or `Deferred Deep Link` Segment event. See [Deep link events](#deep-link-events).


## <a id="additional_setup"></a>Additional AppsFlyer SDK setup

All AppsFlyer SDK configuration lives in your app. Put it in `didFinishLaunching`, next to `initialize(devKey:appId:)`:

```swift
let af = AppsFlyerLib.shared()

// Print SDK messages to the console log
af.isDebug = true

// Enable ESP support for specific URLs
af.resolveDeepLinkURLs = ["afsdktests.com"]

// OneLink ID from your OneLink configuration
af.appInviteOneLinkID = "one_link_id"
```

SDK 7 doesn't wait for the ATT prompt (`waitForATTUserAuthorization` is deprecated). To collect the IDFA before the first session, add `NSUserTrackingUsageDescription` to your Info.plist, request tracking authorization inside the session-ready block, and call `start()` when the prompt completes. See the [AppsFlyer ATT guide](https://support.appsflyer.com/hc/en-us/articles/207032066#integration-35-support-apptrackingtransparency-att):

```swift
import AppTrackingTransparency

af.registerSessionReadyListener {
    if #available(iOS 14, *) {
        ATTrackingManager.requestTrackingAuthorization { _ in
            DispatchQueue.main.async { af.start() }
        }
    } else {
        af.start()
    }
}
```


## <a id="dma_support"></a>Send consent for DMA compliance

For a general introduction to DMA consent data, see [here](https://dev.appsflyer.com/hc/docs/send-consent-for-dma-compliance).

The SDK offers two methods to gather consent data:

- **Through a Consent Management Platform (CMP)**: If the app uses a CMP that complies with the [Transparency and Consent Framework (TCF) v2.2 protocol](https://iabeurope.eu/tcf-supporting-resources/), the SDK can retrieve the consent details automatically.
- **Through a dedicated SDK API**: You pass Google's required consent data to the SDK.

You own the AppsFlyer SDK, so you also own when it starts. If you need consent before the first session, collect it inside the `registerSessionReadyListener` block and call `start()` there once the consent data is set.

### Use a CMP to collect consent data

A CMP that supports TCF v2.2 stores DMA consent data in `UserDefaults`. To let the SDK read it and attach it to every event:

- In `didFinishLaunching`, call `AppsFlyerLib.shared().enableTCFDataCollection(true)` and create the destination as usual.
- In the session-ready block, use the CMP to decide whether to show the consent dialog.
- When the CMP confirms the user's decision and the data is available in `UserDefaults`, call `start()`.

```swift
class AppDelegate: UIResponder, UIApplicationDelegate {
    var analytics: Analytics?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let af = AppsFlyerLib.shared()
        af.initialize(devKey: "AF_DEV_KEY", appId: "APPLE_APP_ID")
        af.handleLaunchOptions(launchOptions)
        af.enableTCFDataCollection(true)
        // Set af.delegate / af.deepLinkDelegate here, before you create the destination.

        analytics = Analytics(configuration: Configuration(writeKey: "SEGMENT_WRITE_KEY").setTrackedApplicationLifecycleEvents(.all))
        analytics?.add(plugin: AppsFlyerDestination())

        af.registerSessionReadyListener {
            if cmpManager.hasConsent() {
                af.start()
            } else {
                cmpManager.withOnCmpButtonClickedCallback { _ in af.start() }
            }
        }
        return true
    }
}
```

### Collect consent data manually

If your app doesn't use a TCF v2.2 CMP, pass the consent data to the SDK with `setConsentData` inside the session-ready block, then call `start()`. First decide whether GDPR applies to the user.

If GDPR applies:

- Check whether you already stored the user's consent. If you didn't, show your consent dialog.
- Create an `AppsFlyerConsent` object with `isUserSubjectToGDPR: true` and the user's answers: `hasConsentForDataUsage` (data use for advertising), `hasConsentForAdsPersonalization` (personalized advertising), and `hasConsentForAdStorage` (ad storage).

```swift
af.registerSessionReadyListener {
    af.setConsentData(AppsFlyerConsent(isUserSubjectToGDPR: true,
                                       hasConsentForDataUsage: true,
                                       hasConsentForAdsPersonalization: true,
                                       hasConsentForAdStorage: true))
    af.start()
}
```

If GDPR doesn't apply:

```swift
af.registerSessionReadyListener {
    af.setConsentData(AppsFlyerConsent(isUserSubjectToGDPR: false,
                                       hasConsentForDataUsage: nil,
                                       hasConsentForAdsPersonalization: nil,
                                       hasConsentForAdStorage: nil))
    af.start()
}
```


## <a id="migration"></a>Migration from 6.x

Version 7.1.0 removes the 6.x public API. The destination no longer owns the AppsFlyer SDK, so each removed call has a replacement on `AppsFlyerLib` in your app (AppsFlyerLib 7.1.0).

### <a id="migration-api"></a>API replacements

| 6.x API | 7.1.0 replacement |
| --- | --- |
| CocoaPods pods `segment-appsflyer-ios` and `segment-appsflyer-ios/Strict` | Swift Package Manager, product `segment-appsflyer-ios`. See [Installation](#installation). The package doesn't offer a strict mode (no-IDFA) variant. |
| Segment analytics-ios | Segment [Analytics-Swift](https://github.com/segmentio/analytics-swift) 1.9.4 or a later 1.x release. |
| `SEGAppsFlyerIntegrationFactory.instance` | `analytics.add(plugin: AppsFlyerDestination())` |
| `createWithLaunchDelegate:` | Set `AppsFlyerLib.shared().delegate` before you create the destination. |
| `createWithLaunchDelegate:andDeepLinkDelegate:` | Set `AppsFlyerLib.shared().delegate` and `AppsFlyerLib.shared().deepLinkDelegate` before you create the destination. |
| `createWithLaunchDelegate:andManualMode:` | Set `AppsFlyerLib.shared().delegate`, and call `start()` from your `registerSessionReadyListener` block when you're ready. |
| `createWithLaunchDelegate:andDeepLinkDelegate:andManualMode:` | Set both delegates on `AppsFlyerLib.shared()`, and call `start()` from your `registerSessionReadyListener` block when you're ready. |
| `createWithManualMode:` | You own `start()`. Call it from your `registerSessionReadyListener` block when you're ready. There's no manual mode flag. |
| `SEGAppsFlyerIntegration` `start` and `initWithSettings:...` | `AppsFlyerLib.shared().initialize(devKey:appId:)`, then `AppsFlyerLib.shared().registerSessionReadyListener { AppsFlyerLib.shared().start() }`. |
| Launch options handling | `AppsFlyerLib.shared().handleLaunchOptions(_:)` |
| Dev key and Apple app ID from the Segment dashboard | The `devKey` and `appId` arguments of `AppsFlyerLib.shared().initialize(devKey:appId:)`. The destination ignores the dashboard fields. |
| `SEGAppsFlyerLibDelegate` | `AppsFlyerLibDelegate`, set as `AppsFlyerLib.shared().delegate`. |
| `SEGAppsFlyerDeepLinkDelegate` | `AppsFlyerDeepLinkDelegate`, set as `AppsFlyerLib.shared().deepLinkDelegate`. |
| `identify` writing `customerUserID` | `AppsFlyerLib.shared().customerUserID = "..."` |
| `identify` writing the `currencyCode` trait | `AppsFlyerLib.shared().currencyCode = "..."` |
| `identify` writing custom data (`email`, `firstName`, `lastName`, `username` traits) | `AppsFlyerLib.shared().customData = [...]` |
| Objective-C API and bridging header | Swift only. |

### <a id="migration-behavior"></a>Behavior changes

- `identify` no longer writes the customer user ID, the SDK currency, or custom data to AppsFlyer. Set them on `AppsFlyerLib.shared()` in your app, using the replacements above.
- There is no manual mode. You own `start()` in all cases.
- The destination now sends `Organic Install` for organic installs and `Install Attributed` for non-organic installs (6.x sent `Install Attributed` for both). It doesn't send `Deep Link Opened` because the SDK 7 adapter channel has no app-open attribution callback.
- The destination now sends `Direct Deep Link` and `Deferred Deep Link` events.
- CocoaPods and analytics-ios aren't supported.
- Minimum deployment target raised from iOS 10 to iOS 13 (and tvOS 13 is now supported).
- Revenue mapping now requires both a numeric `revenue` and a string `currency` property, maps them to `af_revenue` and `af_currency`, and strips the original `revenue` and `currency` keys. A non-numeric `revenue` string is no longer sent as `NaN`.
- The `trackAttributionData` setting is the only dashboard setting the destination reads.


## <a id="known-limitations"></a>Known limitations

- The destination doesn't replay conversion data or deep link results that ran before it was created. Create it at launch.
- If AppsFlyer is stopped when you create the destination, the destination retries registration on subsequent settings updates and tracked events until AppsFlyer is available. While AppsFlyer stays unavailable, tracked events are logged and dropped.
- After you set `AppsFlyerLib.shared().isStopped = true` and then `false`, the destination doesn't re-register. Remove it with `analytics.remove(plugin:)` and add a new `AppsFlyerDestination()`.
- Registering can trigger the deferred deep link. Set `deepLinkDelegate` before you create the destination, or your delegate misses it.


## <a id="examples"></a>Examples

The sample app is in [`examples/SwiftSample`](https://github.com/AppsFlyerSDK/segment-appsflyer-ios/tree/master/examples/SwiftSample). It uses Swift Package Manager and the host-owned setup. Open `examples/SwiftSample/SwiftSample.xcodeproj` in Xcode, copy `examples/SwiftSample/.env.example` to `examples/SwiftSample/.env` and set your AppsFlyer dev key, Apple app ID, and Segment write key there (git ignores `.env`), then run it on a simulator. The project is generated from `project.yml`; after you change that file, run `xcodegen generate` in the sample folder.
