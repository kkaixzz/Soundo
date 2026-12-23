# Soundo

A lightweight native iOS music player built with SwiftUI. No ads, no Wrapped, no social feed.

## What works (Stage 1)

- Audio playback with AVPlayer: queue, play/pause, next/previous, scrubber, shuffle, repeat (off/all/one)
- Background audio, lock screen and Control Center controls, pause on calls and when headphones are unplugged
- Import your own audio files (**Import audio files** on Home or Library). They are copied into the app and kept there
- Mini player, Now Playing and queue screens
- Search over your imported files; Liked tracks for imported files
- Library screens for Liked, Playlists, Following and Uploads, with honest empty states

Sample tracks appear only while the library is empty. They are labelled previews and cannot play.

Only import audio you have the right to use.

## Getting the IPA

Every push to `main` runs the **iOS IPA Build** workflow, which publishes `Soundo-unsigned.ipa` on the repository's **Releases** page. The IPA is **unsigned**: sign it yourself (ESign, Sideloadly, AltStore or an Apple developer account) before installing.

## Music sources

Every source conforms to `MusicSource` (`Soundo/Data/MusicSource.swift`): search, trending, track detail, links, stream URL or embedded playback, and library sections. A source lists what it supports in `capabilities` and is added to `AppModel.sources`.

| Source | State |
| --- | --- |
| Imported files | Working |
| SoundCloud official API | Inactive scaffold, never run against the live service |
| Audius | Planned for Stage 2 |
| SoundCloud links (official embed widget) | Planned for Stage 2 |

## Stage 2 (planned, not built)

- **Audius**: search, trending and full streaming through the public Audius API.
- **SoundCloud links**: paste a track or playlist URL and play it in SoundCloud's official embeddable widget. Stream only: nothing is downloaded or cached. The widget is its own player, so background and lock-screen behaviour need testing on a real device.

## SoundCloud official API (optional, inactive)

Without credentials the app shows "SoundCloud isn't connected" and the sign-in button stays hidden. SoundCloud currently requires a paid **Artist Pro** subscription to register an app, so this is not part of the planned Stage 2.

If you ever get access:

1. Register an app at <https://soundcloud.com/you/apps> (see <https://developers.soundcloud.com/docs/api/register-app>).
2. Set its redirect URI to `soundo://oauth/callback`.
3. Copy `Config/SoundCloud.example.xcconfig` to `Config/SoundCloud.xcconfig` and fill in the client ID and client secret. SoundCloud requires the secret even with PKCE. The file is gitignored.
4. Build. A GitHub Actions build does not have that file, so it needs a step before *Generate Xcode project* that writes it from repository secrets:

```yaml
      - name: SoundCloud credentials
        env:
          SC_ID: ${{ secrets.SOUNDCLOUD_CLIENT_ID }}
          SC_SECRET: ${{ secrets.SOUNDCLOUD_CLIENT_SECRET }}
        run: |
          if [ -n "$SC_ID" ]; then
            printf 'SOUNDCLOUD_CLIENT_ID = %s\nSOUNDCLOUD_CLIENT_SECRET = %s\n' "$SC_ID" "$SC_SECRET" > Config/SoundCloud.xcconfig
          fi
```

**Warning:** the client secret ends up inside the IPA, where anyone can read it. This repository and its releases are public, so do not publish a build that contains credentials.

SoundCloud's [API Terms of Use](https://developers.soundcloud.com/docs/api/terms-of-use) restrict apps that act as an alternative streaming service, require crediting the uploader and SoundCloud with a link back, and forbid storing their content. Read them before using the API. Sign-in happens on SoundCloud's own page: never add a password field to this app.

## Build locally

Install Xcode and XcodeGen, then run:

```sh
xcodegen generate
xcodebuild -project Soundo.xcodeproj -scheme Soundo -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO build
```
