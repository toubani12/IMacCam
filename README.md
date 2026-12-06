<p align="center">
  <img src="IMacCam/Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="128" height="128" alt="IMacCam icon">
</p>

<h1 align="center">IMacCam</h1>

<p align="center">
  <b>Click the notch. Take the shot.</b><br>
  A small macOS camera app that drops down from the notch of your MacBook, with hands-free ✌️ photos and 👌 videos.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/UI-SwiftUI-0A84FF" alt="SwiftUI">
  <img src="https://img.shields.io/badge/camera-AVFoundation-5E5CE6" alt="AVFoundation">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License"></a>
</p>

<p align="center">
  <img src="docs/media/demo.gif" width="900" alt="IMacCam demo: click the notch, take a photo, switch camera, record a video, close">
</p>

<p align="center">
  <a href="docs/media/demo.mp4">Watch the demo in full quality (MP4)</a>
</p>

> The demo and screenshots are illustrated mockups of the interface. The viewfinder shows a drawn scene instead of real camera footage.

## Contents

- [What it does](#what-it-does)
- [Features](#features)
- [How it works](#how-it-works)
- [Using IMacCam](#using-imaccam)
- [Download](#download)
- [Build and run](#build-and-run)
- [Permissions](#permissions)
- [Project layout](#project-layout)
- [License](#license)

## What it does

Most of the time you don't need a camera app sitting in the Dock. You need it for ten seconds: a quick selfie, a photo of a document, a short clip for a colleague.

IMacCam stays out of the way until you click the notch (the black camera housing at the top of a MacBook screen). The camera window drops down right under it with a live preview. You take your photo or video, it lands in Apple Photos, and a second click on the notch puts the window away and switches the camera off.

On a display without a notch, such as an external monitor or an older Mac, the top center of the menu bar works the same way.

## Features

### Opens from the notch

- One click on the notch opens the camera and brings it to the front, even when another app is active.
- A second click closes it. The capture session stops, so the green camera light goes off.
- Works on external displays too, using the top center of their menu bar.
- Can be turned off from the menu bar item or from Settings.

### Live viewfinder and photos

<p align="center"><img src="docs/media/hero.png" width="900" alt="IMacCam window with live preview, PHOTO mode selected and a photo just saved"></p>

- Full window live preview with an iPhone style bottom bar: **PHOTO / VIDEO** switcher, shutter, last capture and a button to open Photos.
- White flash when the photo is taken, then a "Saved to Photos" confirmation.
- The latest capture shows as a thumbnail. Click it to open Photos, or Finder if the file was saved to disk.
- After two captures a strip of the recent shots (up to 8) appears above the mode switcher.
- The **Space** bar works as the shutter.

### Any camera you have

<p align="center"><img src="docs/media/camera-picker.png" width="820" alt="Camera picker listing the built-in camera, iPhone camera, Desk View and a USB webcam"></p>

- Built-in FaceTime HD camera.
- iPhone through **Continuity Camera**, including **Desk View**.
- USB webcams, capture cards and virtual cameras.
- The list updates by itself when a camera is plugged in or removed. If the camera in use disappears, IMacCam switches to the default one.
- Your choice is remembered between launches.

### Framing controls

- **Mirror** (yellow when on): flips the preview and the saved photo or video, like a selfie camera. On by default.
- **Fill / Fit**: fill the window and crop the edges, or show the whole frame with black bars.

### Video recording

<p align="center"><img src="docs/media/recording.png" width="820" alt="Recording a video with the iPhone camera, timer running and red stop button"></p>

- Switch to **VIDEO** and the shutter turns red. Press it to record and again to stop.
- A timer shows how long you have been recording. macOS needs about a second to start the recorder, so the shutter dims for that moment and the timer starts with the file.
- Sound comes from the default microphone. Microphone access is only asked for the first time you switch to VIDEO.
- Videos are saved as `.mov` straight into Photos. If a recording stops on its own (for example the camera is unplugged), whatever was recorded is kept when AVFoundation reports it as usable.

### Hand gestures

Turn on gestures with the ✋ button at the top right of the window (or in Settings), then sign to the camera:

| Sign | What it does |
| --- | --- |
| ✌️ **V** (index and middle fingers up and apart) | Takes a photo after a **3, 2, 1** countdown, so you have time to pose |
| 👌 **OK** (thumb and index in a circle) | Switches to VIDEO and starts recording. Show it again to stop |
| ✋ **Open palm** | Stops a recording, or cancels the photo countdown |

- Hold the sign for **half a second**. A ring around the gesture fills up so you can see it being recognized.
- A sign fires once. To repeat it, lower your hand or change sign, and there's a short pause between two actions, so nothing goes off twice by accident.
- Works with either hand, near or far from the camera, and with any camera, including an iPhone.
- Everything runs on your Mac with Apple's Vision framework. No frame leaves the computer and no extra permission is needed.

### Lives in the menu bar

<p align="center"><img src="docs/media/menu-bar.png" width="520" alt="IMacCam menu bar item with Open Camera, Open on Notch Click, Accessibility status and Quit"></p>

- No Dock icon while the window is closed, only a small aperture icon in the menu bar.
- From there: open the camera, turn the notch trigger on or off, see the Accessibility status, quit.
- While the window is open IMacCam behaves like a normal app, with a Dock icon and menus.

### Saving

- Photos and videos go to **Apple Photos** (add-only access, IMacCam cannot read your library).
- If Photos access is turned off, captures are saved to `~/Pictures/IMacCam` instead, named like `IMacCam-20261206-152001.jpg`.

## How it works

```mermaid
flowchart LR
    A["Click on the notch"] --> B["NotchMonitor<br/>global + local mouse monitors"]
    B -->|inside the notch rect| C["AppDelegate<br/>show or hide the window"]
    C --> D["CameraModel<br/>@MainActor UI state"]
    D --> E["CaptureService<br/>AVCaptureSession on its own queue"]
    E -->|photo data / movie file| F["MediaSaver"]
    E -->|"~12 frames/s"| V["HandPoseDetector<br/>Vision, 21 hand joints"]
    V --> GC["GestureClassifier + GestureTrigger"]
    GC -->|"✌️ 👌 ✋"| D
    F --> G["Apple Photos"]
    F -.->|no Photos access| H["~/Pictures/IMacCam"]
```

### 1. Finding the notch

`NSScreen` describes the notch indirectly. On a notched display `safeAreaInsets.top` is the notch height, and `auxiliaryTopLeftArea` / `auxiliaryTopRightArea` are the usable parts of the menu bar on each side of it. The notch is whatever is left between them:

```
notch.minX = screen.frame.minX + auxiliaryTopLeftArea.width
notch.maxX = screen.frame.maxX - auxiliaryTopRightArea.width
notch.y    = screen.frame.maxY - safeAreaInsets.top ... screen.frame.maxY
```

`NotchGeometry` builds that rectangle in global screen coordinates (the same space `NSEvent.mouseLocation` uses), adds 6 points of tolerance on each side and includes the very top edge, where the cursor sits when it is pushed against the top of the screen. When a screen has no notch it falls back to a 180 point wide area at the top center of that screen's menu bar. This logic is pure and covered by unit tests.

### 2. Catching the click

`NotchMonitor` installs two `NSEvent` monitors for `leftMouseDown`:

- a **global** monitor, for clicks that go to other apps (the usual case, since the menu bar belongs to the frontmost app),
- a **local** monitor, for clicks while IMacCam itself is frontmost.

Each click is checked against the notch of the screen it happened on. Clicks less than 0.4 s apart are ignored so a double click doesn't open and close the window at once. Global mouse monitoring works without special permission on most setups. Granting Accessibility access makes it reliable everywhere, so the app shows a hint until it is granted.

### 3. Coming to the front

IMacCam is a menu bar app (`LSUIElement`). When the notch is clicked it switches to the regular activation policy so it gets a Dock icon and menus, orders the window front and activates itself. Since macOS 14 activation is cooperative and `NSApp.activate()` is often refused while another app is frontmost, so IMacCam asks LaunchServices to open its own running bundle, the same thing `open -a` does, which reliably brings it forward. When the window closes the camera stops and the app goes back to the accessory policy.

### 4. The capture pipeline

`CaptureService` owns the `AVCaptureSession` and makes every change to it on one serial queue:

- **Input:** an `AVCaptureDeviceInput` for the selected camera, found with an `AVCaptureDevice.DiscoverySession` over built-in, Continuity, Desk View and external devices. Switching cameras swaps the input inside `beginConfiguration` / `commitConfiguration` and puts the old one back if the new one can't be added.
- **Photos:** `AVCapturePhotoOutput` with JPEG settings. Each capture gets its own delegate, kept alive until AVFoundation calls back.
- **Video:** `AVCaptureMovieFileOutput` writing a `.mov` to a temporary file. The microphone input is attached the first time you switch to VIDEO.
- **Mirroring** is set on the photo and movie connections, and on the preview layer's connection, which AVFoundation recreates whenever the camera changes.

The Swift side is written for Swift 6 strict concurrency with zero warnings. `CameraModel` is `@MainActor` and `@Observable` and drives the SwiftUI views, while `CaptureService` keeps all of its mutable state on its queue and hands results back through `async` functions.

### 5. Saving

`MediaSaver` asks for add-only Photos access and creates the asset with `PHAssetCreationRequest`: photo data directly, video by moving the temporary file into the library. Without access it writes to `~/Pictures/IMacCam` with a timestamped file name. Video thumbnails come from `AVAssetImageGenerator`.

### 6. Hand gestures

When gestures are on, `CaptureService` adds an `AVCaptureVideoDataOutput` next to the photo and movie outputs, so analysis keeps running during a recording. Late frames are dropped and only about 12 frames per second are analyzed.

- **Detection:** `HandPoseDetector` runs `VNDetectHumanHandPoseRequest` on each frame (up to two hands) and keeps the 21 joints Vision is confident about. It takes about 10 ms per frame on an Apple silicon MacBook.
- **Recognition:** `GestureClassifier` is plain geometry. Every distance is divided by the hand's size (wrist to the base of the middle finger), so the rules don't depend on how far the hand is. A finger counts as up when its tip is clearly farther from the wrist than its middle joint. 👌 is the thumb and index tips touching with the other fingers up. ✌️ is index and middle up with the tips much farther apart than the knuckles, while ring and little stay down. ✋ is all fingers up with the thumb away from the index.
- **Triggering:** `GestureTrigger` is a small state machine. The sign must be held for 0.5 s (a frame or two without a detection is tolerated), the same sign can't fire again until the hand changes, and there's a 1.5 s cooldown after each action.

The classifier and the trigger are pure Swift and covered by unit tests with synthetic hands.

## Using IMacCam

| Action | How |
| --- | --- |
| Open the camera | Click the notch, click the menu bar icon > **Open Camera**, or open the app |
| Take a photo | **PHOTO** mode, then the shutter or **Space** |
| Record a video | **VIDEO** mode, then the shutter or **Space**, and again to stop |
| Hands-free photo | Turn on gestures (✋ button), then hold ✌️ |
| Hands-free video | Hold 👌 to start, 👌 or ✋ to stop |
| Change camera | Camera menu at the top left of the window |
| Mirror / Fill or Fit | Buttons at the top right of the window |
| See your captures | Thumbnail at the bottom left, or the Photos button at the bottom right |
| Close | Click the notch again, or **⌘W** |
| Settings | **⌘,** while the window is open |
| Quit | Menu bar icon > **Quit IMacCam**, or **⌘Q** |

Settings has the notch trigger and gesture toggles, the Accessibility status, and the mirror and fill defaults.

## Download

Grab `IMacCam-1.1.0-macOS.zip` from the [latest release](https://github.com/toubani12/IMacCam/releases/latest), unzip it and move `IMacCam.app` to `/Applications`. It runs on Apple silicon and Intel Macs with macOS 14 or later.

The app is not notarized, so the first time macOS will say it can't verify the developer. Open **System Settings > Privacy & Security**, scroll down and click **Open Anyway** next to IMacCam. Or run once in Terminal:

```sh
xattr -dr com.apple.quarantine /Applications/IMacCam.app
```

## Build and run

Requirements:

- macOS 14 Sonoma or later
- Xcode 16 or later (Swift 6)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

```sh
git clone https://github.com/toubani12/IMacCam.git
cd IMacCam
xcodegen generate
xcodebuild -project IMacCam.xcodeproj -scheme IMacCam -configuration Release -derivedDataPath build build
open build/Build/Products/Release/IMacCam.app
```

To keep it, move `IMacCam.app` to `/Applications`. You can also open `IMacCam.xcodeproj` in Xcode after `xcodegen generate` and press Run.

The `.xcodeproj` is generated from `project.yml` and is not committed. Run `xcodegen generate` again after adding or removing files.

Tests (notch geometry, gesture recognition and timing, file naming):

```sh
xcodebuild -project IMacCam.xcodeproj -scheme IMacCam -derivedDataPath build test
```

There is also a test that uses the real camera to check that gesture analysis keeps running while a video records. It's skipped unless you ask for it:

```sh
TEST_RUNNER_IMACCAM_CAMERA_TESTS=1 xcodebuild -project IMacCam.xcodeproj -scheme IMacCam -derivedDataPath build test
```

### Signing

The project is ad-hoc signed so it builds on any Mac without a developer account. To sign with your own team, set `DEVELOPMENT_TEAM` and `CODE_SIGN_IDENTITY` in `project.yml` and regenerate. With ad-hoc signing macOS may ask for camera permission again after a rebuild, because the signature changes.

## Permissions

| Permission | Why | When it's asked |
| --- | --- | --- |
| Camera | Live preview, photos and videos | First launch |
| Microphone | Sound in videos | First switch to VIDEO |
| Photos (add only) | Saving captures to your library | First capture |
| Accessibility (optional) | Reliable notch click detection | When you click **Allow…** |

Hand gestures need no extra permission: they use the camera feed that's already open, and the analysis happens on your Mac.

The app runs with the hardened runtime and only the camera, audio input and Photos entitlements.

## Project layout

```
IMacCam/
  App/        app entry point, window, menu bar item, activation
  Notch/      NotchGeometry (hit testing) and NotchMonitor (event monitors)
  Camera/     CaptureService (AVFoundation), CameraModel (UI state), MediaSaver, CameraDevice
  Gesture/    HandPoseDetector (Vision), GestureClassifier, GestureTrigger
  UI/         SwiftUI views: viewfinder, top bar, bottom HUD, shutter, settings
  Resources/  Info.plist, entitlements, app icon
IMacCamTests/ unit tests, plus an opt-in camera test
docs/media/   demo and screenshots for this README
project.yml   XcodeGen spec
```

## License

IMacCam is released under the [MIT License](LICENSE). Copyright (c) 2026 Badr Eddine Toubani.
