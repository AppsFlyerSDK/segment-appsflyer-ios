#!/bin/bash
set -e

releaseVersion=$1

# A version whose section was written by hand in RELEASENOTES.md keeps it as is
if grep -q "^### $releaseVersion$" RELEASENOTES.md; then
  rm -f "releasenotes.$releaseVersion"
  exit 0
fi

sed -i '' 's/^/* /' "releasenotes.$releaseVersion"
NEW_VERSION_RELEASE_NOTES=$(cat "releasenotes.$releaseVersion")
NEW_VERSION_SECTION="### $releaseVersion\n$NEW_VERSION_RELEASE_NOTES\n\n"
echo -e "$NEW_VERSION_SECTION$(cat RELEASENOTES.md)" > RELEASENOTES.md

rm -r "releasenotes.$releaseVersion"
