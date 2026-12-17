# 2.7.2+dlct.4

- Photos and videos carry the device's location when the app turns GPS saving on (`ExifPreferences(saveGPSLocation: true)`) and the grant is precise. Root causes: iOS `setupCamera` ignored `exifPreferences` (the preview started with GPS off, and every setup reset it); iOS photos read `[CLLocationManager new].location` with no updates ever started (a stale or nil fix, and a nil fix wrote 0,0); Android awaited a high-accuracy `getCurrentLocation` on every photo (seconds indoors); videos carried no location on either platform.
- One rule decides the fix a capture may carry: `LocationFixPolicy` (iOS `qualifyingFix:captureTime:preciseGranted:`, Android `LocationFixPolicy.qualifies`): a precise grant (iOS full accuracy, Android `ACCESS_FINE_LOCATION`), a fix no older than 60 s, horizontal accuracy no worse than 100 m. No qualifying fix, no location. A capture never waits for a fix.
- Location updates run only while GPS saving is on and the grant is precise, and stop when it is turned off, the grant is revoked or reduced, or the session is disposed: iOS `LocationController setTaggingEnabled:` / `qualifyingFixAt:`, Android `LocationTagger`. Neither asks for a permission.
- Photos: the fix chosen when the shutter fires goes into EXIF GPS. Videos: the fix at record start goes into the movie: iOS `AVAssetWriter.metadata` `com.apple.quicktime.location.ISO6709` (`LocationISO6709`), set before writing starts; Android `FileOutputOptions.Builder.setLocation`.
- iOS location authorization requests answer exactly once (a later status change no longer re-invokes an answered request's callback).
- Tests: `ios/camerawesome/Tests/run_location_fix_policy_tests.sh` (policy + ISO 6709, Mac Catalyst) and `android/src/test/run_location_fix_policy_tests.sh`.

# 2.7.2+dlct.3

- The Swift package declares its `FlutterFramework` dependency, as Flutter's guide for plugin authors requires (https://docs.flutter.dev/packages-and-plugins/swift-package-manager/for-plugin-authors). Without it, Flutter warns that the plugin "is missing a dependency on FlutterFramework" and says this will become an error.
- CI: a `SwiftPM build (iOS)` job builds the example app with Swift Package Manager and fails unless camerawesome links through its Swift package. The example's pubspec turns SwiftPM on for that project only, and its Podfile post_install sets each pod's deployment target to 15.0, the lowest the current Xcode accepts.

# 2.7.2+dlct.2

- Zoom reports and applies the scale the system Camera app shows, on both platforms, so a consumer's "2x" is 2x. Root cause: on iOS the back camera is the virtual triple / dual-wide device, where `videoZoomFactor` 1.0 is the ultra-wide lens, yet `getMinZoom` / `getMaxZoom` / `getOpticalMaxZoom` returned raw device factors (1.0 / 6.0 on an iPhone 13 Pro), so an app labelling them as "1x-6x" showed the Camera app's 1x (wide lens) as "2x". iOS now returns display-scale values (device factor x `displayVideoZoomFactorMultiplier`; before iOS 18, 1 / the first lens switch-over when the device has an ultra-wide constituent): 0.5 / 3.0 / max x 0.5 on that phone. The device is still driven in its own scale; the normalized 0.0-1.0 zoom maps linearly over both, so photos, video and the preview are unchanged for a given normalized value. One owner: `ZoomUtils` (single- and multi-camera previews both use it).
- Android: `setZoom`, `setSmoothZoom` and the initial zoom map the normalized value linearly in zoom RATIO (`CameraControl.setZoomRatio`), matching iOS and the ratios `getMinZoom` / `getMaxZoom` report. CameraX's `setLinearZoom` is linear in crop width, so a consumer's "2x" on a 1x-8x camera came out about 1.14x. One owner: `ZoomRatio`. Removed the unused, incorrect `convertLinearToRatio`.
- Tests: `ios/camerawesome/Tests/run_zoom_utils_tests.sh` (native, runs as Mac Catalyst, no Simulator) and `android/src/test/.../ZoomRatioTest.kt`.

# 2.7.2+dlct.1

- Migrated the Android build to Flutter's built-in Kotlin support per the official plugin-author guide (https://docs.flutter.dev/release/breaking-changes/migrate-to-built-in-kotlin/for-plugin-authors): removed the `kotlin-android` plugin application and the `kotlinOptions` block, and added a top-level `kotlin { compilerOptions { jvmTarget } }` block. Flutter warns that a future release will refuse to build apps whose plugins apply the Kotlin Gradle Plugin directly; this closes that warning for consuming apps on AGP 9 with `android.builtInKotlin=false`. Forward migration, not a workaround — no retire condition.

# 2.7.2

- Fix iOS orientation events never reaching Dart when a consumer subscribes before the camera is created: `setupCameraSensors` now re-attaches stored event sinks (orientation/image/physical, single- and multi-camera) right after creating the camera. The orientation `EventChannel` is broadcast, so its `onListen` fires only on the 0→1 listener transition; an early subscriber (e.g. one listening from a Flutter `initState`, before the first build) was previously orphaned with no chance to re-attach, leaving every orientation consumer dead for the whole camera session.
- Seed orientation reliably on sink attach: `MotionController` now replays the current device orientation when a sink connects, so a late or re-wired subscriber learns the current orientation without waiting for a physical rotation (the change-only stream's one-shot Unknown→current emission is otherwise lost). Extracts the orientation→string mapping to a helper and guards against emitting an unmapped (face up/down) value.

# 2.7.1

- Fix build: import `SingleCameraPreview.h` in `MultiCameraPreview.m` instead of forward declaration (compiler needs full interface to resolve class method selectors)

# 2.7.0

- Fix audio recording regression: remove `addOutputWithNoConnections` from constructor that created hybrid managed/unmanaged session state conflicting with `addOutput` in `initCameraPreview:`
- Fix volume buttons not working during video playback: AVAudioSession lifecycle now managed dynamically (`.playback` default, `.playAndRecord` only while camera is active)
- Video resolution/FPS configuration: `getSupportedVideoConfigurations()` and `setVideoConfiguration(width, height, fps)` APIs
- Format matching by height instead of exact dimensions for broader device compatibility
- Clean up all debug NSLog/print spam from DLCT additions (27 debug logs removed, error logging preserved)
- Audio session SSOT: single lifecycle owner (`SingleCameraPreview` class methods) replaces split AppDelegate + CamerAwesome ownership

# 2.6.0

- Manual exposure control: ISO priority, shutter priority, and full manual modes
- `getExposureCapabilities()` for querying device ISO/shutter ranges at runtime
- `setSmoothZoom()` with native hardware ramping (iOS) and ValueAnimator interpolation (Android)
- `setManualISO()`, `setManualShutterSpeed()`, `setManualExposure()`, `setAutoExposure()`
- Android: Camera2Interop for MANUAL_SENSOR control (requires FULL+ hardware level)
- iOS: `AVCaptureDevice.setExposureModeCustom` and `rampToVideoZoomFactor`
- Graceful degradation on unsupported devices
- Fix `PreviewSize.toSize()` compatibility with Pigeon v21

# 2.5.5

- 🐛 Keep portrait lock in place (no changes to orientation behavior)
- Supports landscape drawer positioning via portrait coordinate system

# 2.5.4

- 🎨 Add 16px bottom spacing to zoom selector for better visual separation from mode selector
- Improves spacing between "1.0X" zoom indicator and "PHOTO/VIDEO" mode buttons

# 2.5.3

- 🐛 Keep portrait lock in CameraAwesome UI for proper button positioning
- 🐛 Fix previewDecoratorBuilder to use View.of(context) for real device orientation detection
- Add logging to AwesomeOrientedWidget to debug native orientation stream
- Add logging to camera_awesome_builder didChangeDependencies
- Allows decorators to detect device rotation while keeping UI elements upright

# 2.5.2

- 🐛 Fix previewDecoratorBuilder not rebuilding on device orientation changes by wrapping with OrientationBuilder

# 2.5.1

- Internal fixes (DLCT custom fork)

# 2.5.0
- Fix iOS camera zoom change crash (thanks @haf and @chaosue)
- Fix camera preview not accurate with the result photo

# 2.4.0

- upgrade cameraX to 1.4.2 (thanks @fabricio-sisplan)
- upgrade dependencies
- preview fit is now contain by default
- Allow simultaneous video recording and image analysis (thanks @haf Henrik Feldt)
- Fix: conflict name between Preview from cameraawesome and a new class preview from flutter (thanks @juarezfranco Juarez Franco)

# 2.0.1

- 🐛 Fix preview orientation on tablets for iOS and Android
- 🐛 Fix preview alignment
- 🐛 Fix get preview size on iOS

# 2.0.0 - Multi camera is here !

Hello everyone 👋 !

We are proud to announce the two most requested features on the official camera
plugin:

- Multi-camera 📹
- Video settings 🎥
- Preview rework 📸

This release introduces breaking changes in order to support above features. See
the
[migration guide](https://docs.page/Apparence-io/camera_awesome/migration_guides/from_1_to_2)
for details.

Here is the complete changelog:

- ✨ Added multi-camera feature, allowing users to display multiple camera
  previews simultaneously. Note that this feature is currently in beta, and we
  do not recommend using it in production.
- ✨ Users can now pass options (such as bitrate, fps, and quality) when
  recording a video.
- ✨ You can now mirror video recording.
- ✨🍏 Implemented brightness and exposure level settings on iOS / iPadOS.
- ✨🤖 Added zoom indicator UI.
- ✨🤖 Video recording is now mirrored if `mirrorFrontCamera` is set to true.
- ♻️🍏 Completely reworked the code for increased clarity and performance.
- 🐛 Fixed patrol tests.
- 🐛 Fixed the use of capture button parameter in awesome bottom actions (thanks
  to @juliuszmandrosz).
- 📝 Added Chinese README.md (thanks to @chyiiiiiiiiiiii).
- ↗️ Android CameraX version is now 1.3.0
- takePhoto ans stopVideoRecording now have callbacks for success and error.
- by default the awesome builder has a filter list but you can pass an empty
  list to remove it

# 1.4.0

- ✨ Add utilities to convert AnalysisImage into JPEG in order to display them
  using `toJpeg()`.
- ✨ Add `preview()` and `analysisOnly()` constructors to
  `CameraAwesomeBuilder`.
- ✨ Volume button trigger to take picture or record/stop video.
- ✨🍏 Add brightness exposure level on iOS / iPadOS.
- 💥 AnalysisConfig has changed slightly its parameters to have
  platform-specific setup.
- 💥 Storage permission is now optional on Android since the introduction of
  `preview()` and `analysisOnly()` modes.
- 🐛🍏 iOS / iPadOS max zoom limit.
- 🐛🤖 Better handle use cases conflicts (video + image analysis on lower-end
  devices) for Android.

# 1.3.1

- 🐛 Fix video recording overlay image.
- 📝 Update README.md (change feature showcase image & fix broken links).

# 1.3.0

- ✨ Customize the built-in UI by setting an `AwesomeTheme`.
- ✨ Top, middle and bottom parts of `CameraAwesomeBuilder.awesome()` can now be
  replaced by your own.
- ✨ Ability to set camera preview alignment and padding.
- ✨ Ability to set aspect ratio, zoom, flash mode and SensorType when switching
  between front and back camera.
- ✨ Enable/disable front camera mirroring.
- ⬆️ Upgrade `image` dependency.
- 🐛 Fix aspect ratio changes animation.
- 🐛 Smoother flash mode changes (Android).
- 🐛 Fix microphone permission (iOS).
- 🐛 Fix recorded video orientation (iOS).
- 🐛 Fix initial aspect ratio not set (iOS).
- 📝 Updated documentation and more examples.
- 🎨 Format code.

# 1.2.1

- Expose Gradle variables to avoid conflict with other plugins.
- iOS aspect ratio fix.

# 1.2.0

- Add filters for photo mode.
- Rework UI for awesome layout.
- Add start and stop method for image analysis.
- **BREAKING** Location and audio recording permissions are now optional. Add
  them to your AndroidManifest manually if you need them.
- Fix preview aspectRatio on iOS.

# 1.1.0

- Use [**pigeon**](https://pub.dev/packages/pigeon) for iOS instead of classic
  method channel.
- Greatly improve performances on analysis mode when FPS limit disabled.
- Fix barcode scrolling to bottom.
- Fix iOS stream guards.

# 1.0.0+4

- Code formatting and linter

# 1.0.0

- Bugfixes (imageAnalysis, initialAspectRatio...)
- Sensor type switching (iOS)
- Improve AI documentation
- Add `previewSize` and `previewRect` to `CameraAwesomeBuilder` builders

# 1.0.0-rc1

- Full rework of the API
- Better feature parity between iOS and Android
- Use the built-in camera UI or make your own
- Add docs.page documentation

# 0.4.0

- Migrate to CameraX instead of Camera2 on Android.
- Add GPS location in Exif photo on Android.
- Add Video recording for Android.

# 0.3.6

- Add GPS location in Exif photo on iOS.
- Fix some issues

# 0.3.4

- Add pinch to zoom.

# 0.3.3

- update android build tools to 30
- fix first permission request crash

# 0.3.2

- Update to Flutter 3.
- Update Android example project.
- Upgrade dependencies.
- Clean some code.

# 0.3.1

- handle app lifecycle (stop camera on background)

# 0.3.0

- Migrate null safety.
- Fixed aspect ratio of camera preview when using smaller image sizes.
- Fixed image capture on older android devices which use continuous (passive)
  focus.
- Fix image capture on iOS

# 0.2.1+1

- build won't show red screen in debug if camerAwesome is running on slow phones
- [Android] bind activity

# 0.2.1

- [iOS] image stream available to use MLkit or other image live processing
- [iOS] code refactoring

# 0.2.0

- [iOS] video recording support
- [iOS] thread and perf enhancements

# 0.1.2+1

- [Android] onDetachedFromActivity : fix stopping the camera should be only done
  if camera has been started
- listen native Orientation should be canceled correctly on dispose
  CameraAwesomeState
- unlock focus now restart session correctly after taking a photo
- takePicture listener now cannot send result more than one time

# 0.1.2

- [Android] get luminosity level from device
- [Android] apply brightness correction

# 0.1.1+1

- [android] fix release onOpenListener after emit result to Flutter platform

# 0.1.1

- prevent starting camera when already open on Flutter side
- stability between rebuilds improved on Flutter side
- [android] check size is correctly set before starting camera
- CameraPreview try 3 times to start if camera is locked (each try are 1s
  ellapsed)
- Fix android zoom when taking picture

# 0.1.0

- image stream available to use MLkit or other image live processing (Only
  android)

# 0.0.2+3

- fix switch camera on Android with new update (now correctly switch ImageReader
  and cameraCharacteristics when switch sensor).

# 0.0.2+1

- comment com.google.gms.google-services from example build.gradle. This is
  aimed only to start our e2e tests on testlabs. Put your own
  google-services.json if you want to start them there.

# 0.0.2

- updated readme

# 0.0.1

- first version. See readme for complete features list
