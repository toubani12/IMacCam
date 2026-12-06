# IMacCam

A small camera app for the Mac that opens when you click the notch.

Click the camera housing at the top of a MacBook screen (or the top center of the menu bar on a display without one) and IMacCam drops down with a live viewfinder. Take a photo or record a video, it goes straight into Apple Photos, and you close the window to put the camera away. When the window is closed the camera is off and the app has no Dock icon, only a small item in the menu bar.

## Features

- Opens on a click on the notch, closes on a second click
- Live preview with a camera picker: built-in camera, iPhone (Continuity Camera), Desk View and USB or virtual cameras, updated when devices are plugged in or removed
- PHOTO and VIDEO modes with an iPhone style shutter, flash animation and a recording timer
- Mirror toggle and Fill / Fit framing
- Saves to Apple Photos, or to `~/Pictures/IMacCam` if Photos access is turned off
- Thumbnail of the last capture plus a strip of recent ones
- Space bar works as the shutter

## Requirements

- macOS 14 Sonoma or later
- Xcode 16 or later (Swift 6, strict concurrency)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

## Build and run

```sh
xcodegen generate
xcodebuild -project IMacCam.xcodeproj -scheme IMacCam -configuration Release -derivedDataPath build build
open build/Build/Products/Release/IMacCam.app
```

Or open `IMacCam.xcodeproj` in Xcode after `xcodegen generate` and press Run.

The `.xcodeproj` is generated from `project.yml` and is not committed. Run `xcodegen generate` again after adding or removing files.

Run the tests with:

```sh
xcodebuild -project IMacCam.xcodeproj -scheme IMacCam -derivedDataPath build test
```

### Signing

The project is ad-hoc signed so it builds on any Mac without an Apple developer account. To sign with your own team, set `DEVELOPMENT_TEAM` and `CODE_SIGN_IDENTITY` in `project.yml` and regenerate.

With ad-hoc signing macOS may ask for camera permission again after a rebuild, because the signature changes.

## Permissions

| Permission | Why |
| --- | --- |
| Camera | Live preview, photos and videos |
| Microphone | Sound in videos (asked the first time you switch to VIDEO) |
| Photos (add only) | Saving captures to your library |
| Accessibility (optional) | Makes the notch click detection reliable on every setup |

## Project layout

```
IMacCam/
  App/        app entry point, window and menu bar item
  Notch/      notch hit testing and the global click monitor
  Camera/     AVFoundation session, capture model, saving to Photos
  UI/         SwiftUI views (viewfinder, top bar, HUD, shutter, settings)
  Resources/  Info.plist, entitlements, assets
IMacCamTests/ unit tests for the notch geometry and file naming
project.yml   XcodeGen spec
```

## License

MIT, see [LICENSE](LICENSE).
