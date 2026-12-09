### 7.1.0
* Updated to AppsFlyer iOS SDK 7.1.0
* Rebuilt as a Segment Analytics-Swift destination, distributed through Swift Package Manager only
* Breaking: minimum deployment target raised from iOS 10 to iOS 13 (and added tvOS 13 support)
* Breaking: the host app now owns AppsFlyer setup and start (`initialize(devKey:appId:)`, delegates, `start()`); the destination no longer configures or starts the SDK
* Breaking: removed manual mode, the factory delegate methods, the Objective-C API, and CocoaPods support
* Breaking: `identify` no longer writes the customer user ID, currency, or custom data to AppsFlyer
* Uses the AppsFlyer SDK 7 adapter listener and reporter, so the destination no longer takes the conversion or deep link delegate slots
* Added `Organic Install`, `Direct Deep Link`, and `Deferred Deep Link` Segment events (`Install Attributed` is now sent for non-organic installs only)
* Breaking: the destination no longer sends `Deep Link Opened`
* Breaking: revenue mapping now requires both `revenue` and `currency`, strips the raw `revenue`/`currency` keys after mapping to `af_revenue`/`af_currency`, and no longer sends non-numeric `revenue` strings as `NaN`
* See the migration section in the README for the replacement of each removed API

### 6.17.8
* Updated AppsFlyer iOS SDK to 6.17.8
* Refactored plugin version to use a single internal constant for improved maintainability
* Improved CI workflow with dynamic iOS simulator detection for enhanced compatibility

### 6.17.7
* Update to Appsflyer SDK 6.17.7.

### 6.17.2
* Update to Appsflyer SDK 6.17.2.

### 6.15.1
* Update to Appsflyer SDK 6.15.1.

### 6.14.3
* Update to Appsflyer SDK 6.14.3.

### 6.13.1
* Update to Appsflyer SDK 6.13.1.

### 6.13.0
* Update to Appsflyer SDK 6.13.0.
* Added support for Google's new EU consent policy

### 6.12.2
* Update to Appsflyer SDK 6.12.2.

### 6.12.1
* Update to Appsflyer SDK 6.12.1.

### 6.10.1
* Update iOS SDK to v6.10.1
* Added ci-cd.
* Added Platform Extension call. 

### 6.9.1
* Updated iOS SDK to v6.9.1
* Added unit tests.
* Added github workflows. 

### 6.8.0
* Updated iOS SDK to v6.8.0
* Add manual mode to start the AppsFlyer SDK

### 6.5.2
* Updated iOS SDK to v6.5.2

### 6.4.4
* Updated iOS SDK to v6.4.4

### 6.4.0
* Updated iOS SDK to v6.4.0

### 6.3.5
* Updated iOS SDK to v6.3.5

### 6.3.4
* Updated iOS SDK to v6.3.24

### 6.3.2
* Updated iOS SDK to v6.3.2

### 6.3.0
* Updated iOS SDK to v6.3.0

### 6.2.61
* Fix podspec

### 6.2.6
* Updated iOS SDK to v6.2.6

### 6.2.4
* Updated iOS SDK to v6.2.4

### 6.2.3
* Updated iOS SDK to v6.2.3

### 6.2.0
* Updated iOS SDK to v6.2.0

### 6.1.5
* Fix: remove debug logs

### 6.1.2
* Updated iOS SDK to v6.1.4

### 6.1.2
* added support for Unified deep linking

### 6.1.1
* added Strict mode SDK

### 6.0.4
* Fix import

### 6.0.3
* Updated iOS SDK to v6.0.3

### 6.0.2
* Updated iOS SDK to v6.0.2

### 6.0.1-beta
* Updated iOS SDK to v6.0.1

### 5.4.0
* Updated iOS SDK to v5.4.0
* Removed analytics version pinning

### 5.1.3
* Fixed issue when first launch was not sent when SDK was initialized later than required

### 5.1.2
* Updated iOS SDK to v5.1.0
* Updated structure of campaign :     
    @"campaign" : @{
            @"ad_group" : @"",
            @"name" : @"None",
            @"source" : @"Email"
        }
* fix bug duplicate Install Attributed events sent
