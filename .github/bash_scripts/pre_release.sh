#!/bin/bash
set -e

# $1 = AppsFlyer SDK version (also the plugin version), $2 = RC version (used only for the git tag by the workflow)
appsflyerLibVersion=$1

if ! [[ "$appsflyerLibVersion" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Invalid AppsFlyer SDK version: '$appsflyerLibVersion'"
  exit 1
fi

sed -r -i '' "s/(AppsFlyerFramework\.git\", exact: \")[0-9]+\.[0-9]+\.[0-9]+(\")/\1$appsflyerLibVersion\2/g" Package.swift

sed -r -i '' "s/(pluginVersion = \")[0-9]+\.[0-9]+\.[0-9]+(\")/\1$appsflyerLibVersion\2/g" Sources/SegmentAppsFlyeriOS/AppsFlyerDestination.swift

sed -r -i '' "s/(## This is a Segment wrapper for AppsFlyer SDK that is built with iOS SDK v)[0-9]+\.[0-9]+\.[0-9]+/\1$appsflyerLibVersion/g" README.md
sed -r -i '' "s/(segment-appsflyer-ios\.git\", exact: \")[0-9]+\.[0-9]+\.[0-9]+(\")/\1$appsflyerLibVersion\2/g" README.md

# Refresh the Package.resolved pin for the new AppsFlyerFramework version
swift package resolve

touch "releasenotes.$appsflyerLibVersion"
