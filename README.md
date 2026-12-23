# Soundo

A lightweight native iOS music-client interface concept built with SwiftUI.

## Current build

- Native SwiftUI app (iOS 17+)
- Home, Search and Library tabs
- Mini-player and Now Playing UI
- Xcode project generated from `project.yml`
- GitHub Actions workflow builds an **unsigned IPA** on a macOS runner

## Downloading the IPA

1. Open the repository's **Actions** tab.
2. Open the latest successful **iOS IPA Build** run.
3. Download the `Soundo-unsigned-IPA` artifact.
4. Extract the artifact ZIP to get `Soundo-unsigned.ipa`.

The IPA is unsigned. It is a build artifact, not directly installable until signed with a valid iOS signing identity and provisioning profile.

## SoundCloud integration status

SoundCloud login, account-library sync, search and audio streaming are **not implemented**. The current UI uses clearly labelled preview data. Do not enter SoundCloud credentials into this app.

Before adding OAuth or playback, register the app with SoundCloud and confirm that the intended third-party client use and playback model are permitted by SoundCloud's current API terms and approvals. Never collect a user's SoundCloud password.

Official references:
- https://developers.soundcloud.com/docs/api/guide.html
- https://developers.soundcloud.com/docs/api/terms-of-use

## Build locally

Install Xcode and XcodeGen, then run:

```sh
xcodegen generate
xcodebuild -project Soundo.xcodeproj -scheme Soundo -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO build
```


Initial GitHub Actions build is enabled.

Build note: shared player styling is declared at module scope so the Now Playing screen can access it.
