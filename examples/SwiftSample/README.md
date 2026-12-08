# SwiftSample

A minimal iOS app that uses the `segment-appsflyer-ios` Swift package from this repo by local path. It shows the host-owned setup for AppsFlyer SDK 7.1.0: the app initializes and starts AppsFlyer, and the destination only bridges events to Segment.

## Set your keys

Copy `.env.example` to `.env` in this folder and fill in your keys. Git ignores `.env`, so your keys stay local.

```bash
cp .env.example .env
```

- `AF_DEV_KEY`: your AppsFlyer dev key.
- `APPLE_APP_ID`: your Apple app ID (digits only).
- `SEGMENT_WRITE_KEY`: your Segment write key.

`Keys.xcconfig` includes `.env` as build settings, so Xcode fills the values into the app's `Info.plist`, and `AppDelegate.swift` reads them from there. Values can't contain `//`, because xcconfig treats it as a comment. Without `.env`, the app launches and prints a message instead of starting AppsFlyer. After you edit `.env`, rebuild.

## Run it

- Open `SwiftSample.xcodeproj` in Xcode.
- Pick an iOS simulator and run the `SwiftSample` scheme.
- Tap **Track Purchase**. The app tracks `Purchase` with `revenue: 9.99` and `currency: "USD"`.

To build from the command line:

```bash
xcodebuild build -project SwiftSample.xcodeproj -scheme SwiftSample \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

## Regenerate the project

The project comes from `project.yml`. After you change it, run [XcodeGen](https://github.com/yonaskolb/XcodeGen) in this folder:

```bash
xcodegen generate
```
