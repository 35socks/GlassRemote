# Glass Remote

A Roku remote for iPhone, styled after the Apple TV Siri Remote. Black and white, SF type throughout, and every control made of Liquid Glass on iOS 26: glass keys with a lit rim, a large glass touchpad, all on a plain black background. Controls in Control Center too.

## What's in it

- **Touchpad** — tap anywhere for OK (hold for a long-press OK), or swipe for exactly one arrow press (rest your finger after it to hold that arrow).
- **Long press** — hold OK, an arrow, Back, Home, Play/Pause, Rewind, Instant Replay, Options or Fast Forward for about half a second. You feel a firmer tap and a ring lights up around the key, and the key is held down on the Roku (ECP `keydown`) until you lift your finger (`keyup`), just like holding a button on a physical remote. Hold Rewind or Fast Forward to scan, or hold OK where an app uses it. Slide your finger off a key to cancel. A held key is released if the touch is interrupted or the app leaves the screen.
- **Siri Remote layout** — Back | Home, Play/Pause | Volume, Mute | Volume. The volume rocker repeats while held.
- **Playback row** — Rewind, Instant Replay, Options (✱), Fast Forward.
- **Apps** — slide left or right anywhere off the touchpad for a translucent screen of your channels over a wallpaper you pick from Photos. Tap an app for a glass preview card with its description and Open and Favourite buttons. Star favourites to list them first.
- **Keyboard** — types into Roku search and sign-in boxes as you type, including deletes.
- **TV name** — shown inside the touchpad; it fades when the remote is idle and returns on touch. Tap it to switch devices or add one by IP.
- **Auto-discovery** — finds Rokus on your Wi-Fi as soon as the app opens and follows a device if its IP address changes.
- **Control Center** — Roku Remote (opens app), Play/Pause, Home, Mute and Power. These work without opening the app, and also on the Lock Screen and Action button.
- **Siri & Shortcuts** — "Press Play/Pause on Glass Remote", "Open Glass Remote", or any button from the Shortcuts app.

Removed from the Roku app: promotions, Roku search, microphone, the 123 pad, the live TV guide, and private listening (headphones) — that needs Roku's private audio stream, which isn't part of the public control API.

## Build the IPA with GitHub

1. Create a new GitHub repository and push this folder to the `main` branch.
2. GitHub Actions runs **Build unsigned IPA** automatically (or run it from the Actions tab).
3. When it finishes, open the run and download **GlassRemote-unsigned-ipa**.

The workflow uses the `macos-26` runner with the newest Xcode 26, generates the Xcode project with XcodeGen from `project.yml`, builds without signing, and zips `Payload/GlassRemote.app` into `GlassRemote-unsigned.ipa`.

To open it in Xcode on a Mac instead: `brew install xcodegen && xcodegen generate && open GlassRemote.xcodeproj`.

## Install

Sign the IPA with your own Apple ID using Sideloadly, AltStore, or similar. Requires iOS 18 or later; Liquid Glass appears on iOS 26+, with a frosted-material fallback on earlier versions.

**Control Center controls share the selected Roku through the App Group `group.com.example.glassremote`.** If your signing tool can't keep App Groups (free Apple IDs often can't), the controls still work: they scan the network and use the first Roku they find, which takes a few seconds the first time.

If you sign it yourself, change `com.example` in `project.yml` and `Shared/DeviceStore.swift` to your own identifier.

## On the Roku

Since Roku OS 14.1, button presses need **Settings › System › Advanced system settings › Control by mobile apps** set to enabled (Network access: Default). If it's in Limited mode the app tells you so.

## How discovery works

Roku's documented method is SSDP multicast, but iOS only allows multicast for apps with Apple's special multicast entitlement, which unsigned builds can't have. So the app runs SSDP and a subnet sweep at the same time: it asks every address on your Wi-Fi /24 for `http://<ip>:8060/query/device-info`, 48 at a time, which only needs the Local Network permission. A typical network is scanned in a few seconds.

## Project layout

```
project.yml                    XcodeGen spec (app + Control Center extension)
.github/workflows/build.yml    Unsigned IPA build
App/                           SwiftUI app: remote, touchpad, device picker, keyboard
Shared/                        Roku ECP client, discovery, storage, App Intents
Widget/                        Control Center controls (WidgetKit ControlWidget)
```

## Icons

In-app icons are from [Lucide](https://lucide.dev) (ISC, see `LUCIDE-LICENSE`). Control Center and Shortcuts use SF Symbols, which iOS requires there without custom symbol files.
