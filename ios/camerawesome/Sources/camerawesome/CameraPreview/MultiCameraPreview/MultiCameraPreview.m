//
//  MultiCameraPreview.m
//  camerawesome
//
//  Created by Dimitri Dessus on 28/03/2023.
//

#import "MultiCameraPreview.h"
#import "ZoomUtils.h"
#import "SingleCameraPreview.h"

@implementation MultiCameraPreview {
  BOOL _isDisposing;
}

- (instancetype)initWithSensors:(NSArray<PigeonSensor *> *)sensors
              mirrorFrontCamera:(BOOL)mirrorFrontCamera
           enablePhysicalButton:(BOOL)enablePhysicalButton
                aspectRatioMode:(AspectRatio)aspectRatioMode
                    captureMode:(CaptureModes)captureMode
                  dispatchQueue:(dispatch_queue_t)dispatchQueue {
  if (self = [super init]) {
    _dispatchQueue = dispatchQueue;
    
    _textures = [NSMutableArray new];
    _devices = [NSMutableArray new];
    
    _aspectRatio = aspectRatioMode;
    _mirrorFrontCamera = mirrorFrontCamera;
    
    _motionController = [[MotionController alloc] init];
    _locationController = [[LocationController alloc] init];
    _physicalButtonController = [[PhysicalButtonController alloc] init];
    
    if (enablePhysicalButton) {
      [_physicalButtonController startListening];
    }

    [_motionController startMotionDetection];

    [self configInitialSession:sensors];

    // CRITICAL FIX: Add observers for session errors and interruptions
    // Fixes preview freeze after video recording stops (error -11800/-10868)
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleSessionRuntimeError:)
                                                 name:AVCaptureSessionRuntimeErrorNotification
                                               object:_cameraSession];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleSessionDidStopRunning:)
                                                 name:AVCaptureSessionDidStopRunningNotification
                                               object:_cameraSession];
  }

  return self;
}

/// Set orientation stream Flutter sink
- (void)setOrientationEventSink:(FlutterEventSink)orientationEventSink {
  if (_motionController != nil) {
    [_motionController setOrientationEventSink:orientationEventSink];
  }
}

/// Set physical button Flutter sink
- (void)setPhysicalButtonEventSink:(FlutterEventSink)physicalButtonEventSink {
  if (_physicalButtonController != nil) {
    [_physicalButtonController setPhysicalButtonEventSink:physicalButtonEventSink];
  }
}

#pragma mark - Session Error Handling

/// Handle AVCaptureSession runtime errors (e.g., error -11800 after stopping video)
/// Automatically restarts the session to prevent frozen preview
- (void)handleSessionRuntimeError:(NSNotification *)notification {
  NSError *error = notification.userInfo[AVCaptureSessionErrorKey];
  NSLog(@"AVCaptureSession runtime error: %@", error);

  // Error -11800 (with underlying -10868) occurs after stopping video recording.
  // The session tries to reconfigure audio inputs/outputs and fails.
  // Restart the session to recover.
  if (error.code == AVErrorUnknown || error.code == -11800) {
    dispatch_async(dispatch_get_main_queue(), ^{
      if (![self->_cameraSession isRunning]) {
        [self->_cameraSession startRunning];
      }
    });
  }
}

/// Handle AVCaptureSession stopped unexpectedly — restart to prevent frozen preview.
/// Skipped during intentional disposal so volume buttons restore properly.
- (void)handleSessionDidStopRunning:(NSNotification *)notification {
  if (_isDisposing) {
    NSLog(@"MultiCameraPreview: Session stopped during dispose — NOT restarting");
    return;
  }
  NSLog(@"AVCaptureSession stopped unexpectedly — restarting");
  dispatch_async(dispatch_get_main_queue(), ^{
    if (!self->_isDisposing) {
      [self->_cameraSession startRunning];
    }
  });
}

- (void)dispose {
  NSLog(@"MultiCameraPreview: dispose called — setting _isDisposing flag");
  _isDisposing = YES;
  [_locationController setTaggingEnabled:NO]; // DLCT: no location updates once the session closes

  // Remove session observers (belt-and-suspenders with _isDisposing flag)
  [[NSNotificationCenter defaultCenter] removeObserver:self
                                                  name:AVCaptureSessionRuntimeErrorNotification
                                                object:_cameraSession];
  [[NSNotificationCenter defaultCenter] removeObserver:self
                                                  name:AVCaptureSessionDidStopRunningNotification
                                                object:_cameraSession];

  [self stop];
  NSLog(@"MultiCameraPreview: stopping physical button listener");
  [self.physicalButtonController stopListening];
  [self.motionController stopMotionDetection];
  [self cleanSession];

  // Restore audio session to .playback so volume buttons work for media playback
  [SingleCameraPreview restorePlaybackAudioSession];
}

- (void)stop {
  [self.cameraSession stopRunning];
}

- (void)cleanSession {
  [self.cameraSession beginConfiguration];
  
  for (CameraDeviceInfo *camera in self.devices) {
    [self.cameraSession removeConnection:camera.captureConnection];
    [self.cameraSession removeInput:camera.deviceInput];
    [self.cameraSession removeOutput:camera.videoDataOutput];
  }
  
  [self.devices removeAllObjects];
}

// Zoom getters report the DISPLAYED scale, not raw videoZoomFactor (see ZoomUtils.h).
- (CGFloat)getMinZoom {
  AVCaptureDevice *mainDevice = self.devices.firstObject.device;
  return [ZoomUtils deviceMinZoomFactor:mainDevice] * [ZoomUtils displayMultiplierForDevice:mainDevice];
}

- (CGFloat)getMaxZoom {
  AVCaptureDevice *mainDevice = self.devices.firstObject.device;
  return [ZoomUtils deviceMaxZoomFactor:mainDevice] * [ZoomUtils displayMultiplierForDevice:mainDevice];
}

- (CGFloat)getOpticalMaxZoom {
  AVCaptureDevice *mainDevice = self.devices.firstObject.device;
  return [ZoomUtils deviceOpticalMaxZoomFactor:mainDevice] * [ZoomUtils displayMultiplierForDevice:mainDevice];
}

/// Set zoom level
- (void)setZoom:(float)value error:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  AVCaptureDevice *mainDevice = self.devices.firstObject.device;

  CGFloat scaledZoom = [ZoomUtils deviceZoomFactorForNormalized:value device:mainDevice];
  
  NSError *zoomError;
  if ([mainDevice lockForConfiguration:&zoomError]) {
    mainDevice.videoZoomFactor = scaledZoom;
    [mainDevice unlockForConfiguration];
  } else {
    *error = [FlutterError errorWithCode:@"ZOOM_NOT_SET" message:@"can't set the zoom value" details:[zoomError localizedDescription]];
  }
}

- (void)focusOnPoint:(CGPoint)position preview:(CGSize)preview error:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  AVCaptureDevice *mainDevice = self.devices.firstObject.device;
  NSError *lockError;
  if ([mainDevice isFocusModeSupported:AVCaptureFocusModeAutoFocus] && [mainDevice isFocusPointOfInterestSupported]) {
    if ([mainDevice lockForConfiguration:&lockError]) {
      if (lockError != nil) {
        *error = [FlutterError errorWithCode:@"FOCUS_ERROR" message:@"impossible to set focus point" details:@""];
        return;
      }
      
      [mainDevice setFocusPointOfInterest:position];
      [mainDevice setFocusMode:AVCaptureFocusModeContinuousAutoFocus];
      
      [mainDevice unlockForConfiguration];
    }
  }
}

- (void)setExifPreferencesGPSLocation:(bool)gpsLocation completion:(void(^)(NSNumber *_Nullable, FlutterError *_Nullable))completion {
  // DLCT (2.7.2+dlct.4): the location controller owns tagging; it runs updates only while tagging is on.
  if (gpsLocation) {
    __weak LocationController *locationController = _locationController;
    [_locationController requestWhenInUseAuthorizationOnGranted:^{
      [locationController setTaggingEnabled:YES];
      completion(@(YES), nil);
    } declined:^{
      [locationController setTaggingEnabled:NO];
      completion(@(NO), nil);
    }];
  } else {
    [_locationController setTaggingEnabled:NO];
    completion(@(YES), nil);
  }
}

- (void)setMirrorFrontCamera:(bool)value error:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  _mirrorFrontCamera = value;
}

- (void)setBrightness:(NSNumber *)brightness error:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  AVCaptureDevice *mainDevice = self.devices.firstObject.device;
  NSError *brightnessError = nil;
  if ([mainDevice lockForConfiguration:&brightnessError]) {
    AVCaptureExposureMode exposureMode = AVCaptureExposureModeContinuousAutoExposure;
    if ([mainDevice isExposureModeSupported:exposureMode]) {
      [mainDevice setExposureMode:exposureMode];
    }
    
    CGFloat minExposureTargetBias = mainDevice.minExposureTargetBias;
    CGFloat maxExposureTargetBias = mainDevice.maxExposureTargetBias;
    
    CGFloat exposureTargetBias = minExposureTargetBias + (maxExposureTargetBias - minExposureTargetBias) * [brightness floatValue];
    exposureTargetBias = MAX(minExposureTargetBias, MIN(maxExposureTargetBias, exposureTargetBias));
    
    [mainDevice setExposureTargetBias:exposureTargetBias completionHandler:nil];
    [mainDevice unlockForConfiguration];
  } else {
    *error = [FlutterError errorWithCode:@"BRIGHTNESS_NOT_SET" message:@"can't set the brightness value" details:[brightnessError localizedDescription]];
  }
}

// === MANUAL EXPOSURE ===

- (ExposureCapabilities *)getExposureCapabilities {
  AVCaptureDevice *mainDevice = self.devices.firstObject.device;
  BOOL isSupported = [mainDevice isExposureModeSupported:AVCaptureExposureModeCustom];

  double minISO = isSupported ? (double)mainDevice.activeFormat.minISO : 0;
  double maxISO = isSupported ? (double)mainDevice.activeFormat.maxISO : 0;

  CMTime minDuration = mainDevice.activeFormat.minExposureDuration;
  CMTime maxDuration = mainDevice.activeFormat.maxExposureDuration;
  double minShutter = isSupported ? CMTimeGetSeconds(minDuration) : 0;
  double maxShutter = isSupported ? CMTimeGetSeconds(maxDuration) : 0;

  double currentISO = (double)mainDevice.ISO;
  double currentShutter = CMTimeGetSeconds(mainDevice.exposureDuration);

  return [ExposureCapabilities makeWithIsManualExposureSupported:isSupported
                                                         minISO:minISO
                                                         maxISO:maxISO
                                                minShutterSpeed:minShutter
                                                maxShutterSpeed:maxShutter
                                                     currentISO:currentISO
                                            currentShutterSpeed:currentShutter];
}

- (void)setManualISO:(double)iso completion:(void (^)(FlutterError * _Nullable))completion {
  AVCaptureDevice *mainDevice = self.devices.firstObject.device;
  if (![mainDevice isExposureModeSupported:AVCaptureExposureModeCustom]) {
    completion([FlutterError errorWithCode:@"MANUAL_EXPOSURE_UNSUPPORTED" message:@"manual exposure is not supported on this device" details:nil]);
    return;
  }

  NSError *lockError;
  if ([mainDevice lockForConfiguration:&lockError]) {
    if (iso < 0) {
      [mainDevice setExposureMode:AVCaptureExposureModeContinuousAutoExposure];
    } else {
      float clampedISO = MAX(mainDevice.activeFormat.minISO, MIN(mainDevice.activeFormat.maxISO, (float)iso));
      [mainDevice setExposureModeCustomWithDuration:AVCaptureExposureDurationCurrent ISO:clampedISO completionHandler:^(CMTime syncTime) {
        completion(nil);
      }];
      [mainDevice unlockForConfiguration];
      return;
    }
    [mainDevice unlockForConfiguration];
    completion(nil);
  } else {
    completion([FlutterError errorWithCode:@"EXPOSURE_LOCK_FAILED" message:@"can't lock device for configuration" details:[lockError localizedDescription]]);
  }
}

- (void)setManualShutterSpeed:(double)durationInSeconds completion:(void (^)(FlutterError * _Nullable))completion {
  AVCaptureDevice *mainDevice = self.devices.firstObject.device;
  if (![mainDevice isExposureModeSupported:AVCaptureExposureModeCustom]) {
    completion([FlutterError errorWithCode:@"MANUAL_EXPOSURE_UNSUPPORTED" message:@"manual exposure is not supported on this device" details:nil]);
    return;
  }

  NSError *lockError;
  if ([mainDevice lockForConfiguration:&lockError]) {
    if (durationInSeconds < 0) {
      [mainDevice setExposureMode:AVCaptureExposureModeContinuousAutoExposure];
    } else {
      CMTime minDuration = mainDevice.activeFormat.minExposureDuration;
      CMTime maxDuration = mainDevice.activeFormat.maxExposureDuration;
      CMTime targetDuration = CMTimeMakeWithSeconds(durationInSeconds, 1000000000);
      CMTime clampedDuration = CMTimeMaximum(minDuration, CMTimeMinimum(maxDuration, targetDuration));
      [mainDevice setExposureModeCustomWithDuration:clampedDuration ISO:AVCaptureISOCurrent completionHandler:^(CMTime syncTime) {
        completion(nil);
      }];
      [mainDevice unlockForConfiguration];
      return;
    }
    [mainDevice unlockForConfiguration];
    completion(nil);
  } else {
    completion([FlutterError errorWithCode:@"EXPOSURE_LOCK_FAILED" message:@"can't lock device for configuration" details:[lockError localizedDescription]]);
  }
}

- (void)setManualExposure:(double)iso durationInSeconds:(double)durationInSeconds completion:(void (^)(FlutterError * _Nullable))completion {
  AVCaptureDevice *mainDevice = self.devices.firstObject.device;
  if (![mainDevice isExposureModeSupported:AVCaptureExposureModeCustom]) {
    completion([FlutterError errorWithCode:@"MANUAL_EXPOSURE_UNSUPPORTED" message:@"manual exposure is not supported on this device" details:nil]);
    return;
  }

  NSError *lockError;
  if ([mainDevice lockForConfiguration:&lockError]) {
    float resolvedISO;
    if (iso < 0) {
      resolvedISO = AVCaptureISOCurrent;
    } else {
      resolvedISO = MAX(mainDevice.activeFormat.minISO, MIN(mainDevice.activeFormat.maxISO, (float)iso));
    }

    CMTime resolvedDuration;
    if (durationInSeconds < 0) {
      resolvedDuration = AVCaptureExposureDurationCurrent;
    } else {
      CMTime minDuration = mainDevice.activeFormat.minExposureDuration;
      CMTime maxDuration = mainDevice.activeFormat.maxExposureDuration;
      CMTime targetDuration = CMTimeMakeWithSeconds(durationInSeconds, 1000000000);
      resolvedDuration = CMTimeMaximum(minDuration, CMTimeMinimum(maxDuration, targetDuration));
    }

    [mainDevice setExposureModeCustomWithDuration:resolvedDuration ISO:resolvedISO completionHandler:^(CMTime syncTime) {
      completion(nil);
    }];
    [mainDevice unlockForConfiguration];
  } else {
    completion([FlutterError errorWithCode:@"EXPOSURE_LOCK_FAILED" message:@"can't lock device for configuration" details:[lockError localizedDescription]]);
  }
}

- (void)setAutoExposure:(void (^)(FlutterError * _Nullable))completion {
  AVCaptureDevice *mainDevice = self.devices.firstObject.device;
  NSError *lockError;
  if ([mainDevice lockForConfiguration:&lockError]) {
    if ([mainDevice isExposureModeSupported:AVCaptureExposureModeContinuousAutoExposure]) {
      [mainDevice setExposureMode:AVCaptureExposureModeContinuousAutoExposure];
    }
    [mainDevice unlockForConfiguration];
    completion(nil);
  } else {
    completion([FlutterError errorWithCode:@"EXPOSURE_LOCK_FAILED" message:@"can't lock device for configuration" details:[lockError localizedDescription]]);
  }
}

// === SMOOTH ZOOM ===

- (void)setSmoothZoom:(float)zoom rate:(float)rate completion:(void (^)(FlutterError * _Nullable))completion {
  AVCaptureDevice *mainDevice = self.devices.firstObject.device;
  CGFloat scaledZoom = [ZoomUtils deviceZoomFactorForNormalized:zoom device:mainDevice];

  NSError *lockError;
  if ([mainDevice lockForConfiguration:&lockError]) {
    [mainDevice rampToVideoZoomFactor:scaledZoom withRate:rate];
    [mainDevice unlockForConfiguration];
    completion(nil);
  } else {
    completion([FlutterError errorWithCode:@"SMOOTH_ZOOM_NOT_SET" message:@"can't set smooth zoom" details:[lockError localizedDescription]]);
  }
}

/// Set flash mode
- (void)setFlashMode:(CameraFlashMode)flashMode error:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  AVCaptureDevice *mainDevice = self.devices.firstObject.device;
  
  if (![mainDevice hasFlash]) {
    *error = [FlutterError errorWithCode:@"FLASH_UNSUPPORTED" message:@"flash is not supported on this device" details:@""];
    return;
  }
  
  if (mainDevice.position == AVCaptureDevicePositionFront) {
    *error = [FlutterError errorWithCode:@"FLASH_UNSUPPORTED" message:@"can't set flash for portrait mode" details:@""];
    return;
  }
  
  NSError *lockError;
  [self.devices.firstObject.device lockForConfiguration:&lockError];
  if (lockError != nil) {
    *error = [FlutterError errorWithCode:@"FLASH_ERROR" message:@"impossible to change configuration" details:@""];
    return;
  }
  
  switch (flashMode) {
    case None:
      _torchMode = AVCaptureTorchModeOff;
      _flashMode = AVCaptureFlashModeOff;
      break;
    case On:
      _torchMode = AVCaptureTorchModeOff;
      _flashMode = AVCaptureFlashModeOn;
      break;
    case Auto:
      _torchMode = AVCaptureTorchModeAuto;
      _flashMode = AVCaptureFlashModeAuto;
      break;
    case Always:
      _torchMode = AVCaptureTorchModeOn;
      _flashMode = AVCaptureFlashModeOn;
      break;
    default:
      _torchMode = AVCaptureTorchModeAuto;
      _flashMode = AVCaptureFlashModeAuto;
      break;
  }
  
  [mainDevice setTorchMode:_torchMode];
  [mainDevice unlockForConfiguration];
}

- (void)refresh {
  if ([self.cameraSession isRunning]) {
    [self.cameraSession stopRunning];
  }
  dispatch_async(_dispatchQueue, ^{
    [self.cameraSession startRunning];
  });
}

- (void)configInitialSession:(NSArray<PigeonSensor *> *)sensors {
  self.cameraSession = [[AVCaptureMultiCamSession alloc] init];

  // CRITICAL FIX: Disable automatic AVAudioSession configuration
  // Fixes iOS bug where subsequent video recordings lose audio (#30689, #131553)
  // CameraAwesome's auto-configuration interferes with proper audio session management
  // By disabling this, we rely on the app's proper AVAudioSession setup in AppDelegate
  self.cameraSession.automaticallyConfiguresApplicationAudioSession = NO;

  for (int i = 0; i < [sensors count]; i++) {
    CameraPreviewTexture *previewTexture = [[CameraPreviewTexture alloc] init];
    [self.textures addObject:previewTexture];
  }
  
  [self setSensors:sensors];
  
  [self.cameraSession commitConfiguration];
}

- (void)setSensors:(NSArray<PigeonSensor *> *)sensors {
  [self cleanSession];
  
  _sensors = sensors;
  
  for (int i = 0; i < [sensors count]; i++) {
    PigeonSensor *sensor = sensors[i];
    [self addSensor:sensor withIndex:i];
  }
  
  [self.cameraSession commitConfiguration];
}

- (void)start {
  // Switch audio session to .playAndRecord for video recording capability
  [SingleCameraPreview activateRecordingAudioSession];
  dispatch_async(_dispatchQueue, ^{
    [self.cameraSession startRunning];
  });
}

- (CGSize)getEffectivPreviewSize {
  // TODO
  return CGSizeMake(1920, 1080);
}

- (BOOL)addSensor:(PigeonSensor *)sensor withIndex:(int)index {
  AVCaptureDevice *device = [self selectAvailableCamera:sensor];;
  
  if (device == nil) {
    return NO;
  }
  
  NSError *error = nil;
  AVCaptureDeviceInput *deviceInput = [[AVCaptureDeviceInput alloc] initWithDevice:device error:&error];
  if (![self.cameraSession canAddInput:deviceInput]) {
    return NO;
  }
  [self.cameraSession addInputWithNoConnections:deviceInput];
  
  AVCaptureVideoDataOutput *videoDataOutput = [[AVCaptureVideoDataOutput alloc] init];
  videoDataOutput.videoSettings = @{(__bridge NSString *)kCVPixelBufferPixelFormatTypeKey : @(kCVPixelFormatType_32BGRA)};
  [videoDataOutput setSampleBufferDelegate:self queue:self.dispatchQueue];
  
  if (![self.cameraSession canAddOutput:videoDataOutput]) {
    return NO;
  }
  [self.cameraSession addOutputWithNoConnections:videoDataOutput];
  
  AVCaptureInputPort *port = [[deviceInput portsWithMediaType:AVMediaTypeVideo
                                             sourceDeviceType:device.deviceType
                                         sourceDevicePosition:device.position] firstObject];
  AVCaptureConnection *captureConnection = [[AVCaptureConnection alloc] initWithInputPorts:@[port] output:videoDataOutput];
  
  if (![self.cameraSession canAddConnection:captureConnection]) {
    return NO;
  }
  [self.cameraSession addConnection:captureConnection];
  
  [captureConnection setVideoOrientation:AVCaptureVideoOrientationPortrait];
  [captureConnection setAutomaticallyAdjustsVideoMirroring:NO];
  [captureConnection setVideoMirrored:sensor.position == PigeonSensorPositionFront];
  
  // Creating photo output
  AVCapturePhotoOutput *capturePhotoOutput = [AVCapturePhotoOutput new];
  [capturePhotoOutput setHighResolutionCaptureEnabled:YES];
  [self.cameraSession addOutput:capturePhotoOutput];
  
  // move this all this in the cameradevice object
  CameraDeviceInfo *cameraDevice = [[CameraDeviceInfo alloc] init];
  cameraDevice.captureConnection = captureConnection;
  cameraDevice.deviceInput = deviceInput;
  cameraDevice.videoDataOutput = videoDataOutput;
  cameraDevice.device = device;
  cameraDevice.capturePhotoOutput = capturePhotoOutput;
  
  [_devices addObject:cameraDevice];
  
  return YES;
}

/// Get the first available camera on device (front or rear)
- (AVCaptureDevice *)selectAvailableCamera:(PigeonSensor *)sensor {
  if (sensor.deviceId != nil) {
    return [AVCaptureDevice deviceWithUniqueID:sensor.deviceId];
  }
  
  // TODO: add dual & triple camera
  NSArray<AVCaptureDevice *> *devices = [[NSArray alloc] init];
  AVCaptureDeviceDiscoverySession *discoverySession = [AVCaptureDeviceDiscoverySession discoverySessionWithDeviceTypes:@[ AVCaptureDeviceTypeBuiltInWideAngleCamera, AVCaptureDeviceTypeBuiltInTelephotoCamera, AVCaptureDeviceTypeBuiltInUltraWideCamera, ]
                                                                                                             mediaType:AVMediaTypeVideo
                                                                                                              position:AVCaptureDevicePositionUnspecified];
  devices = discoverySession.devices;
  
  for (AVCaptureDevice *device in devices) {
    if (sensor.type != PigeonSensorTypeUnknown) {
      AVCaptureDeviceType deviceType = [SensorUtils deviceTypeFromSensorType:sensor.type];
      if ([device deviceType] == deviceType) {
        return [AVCaptureDevice deviceWithUniqueID:[device uniqueID]];
      }
    } else if (sensor.position != PigeonSensorPositionUnknown) {
      NSInteger cameraType = (sensor.position == PigeonSensorPositionFront) ? AVCaptureDevicePositionFront : AVCaptureDevicePositionBack;
      if ([device position] == cameraType) {
        return [AVCaptureDevice deviceWithUniqueID:[device uniqueID]];
      }
    }
  }
  return nil;
}

- (void)setAspectRatio:(AspectRatio)ratio {
  _aspectRatio = ratio;
}

- (void)setPreviewSize:(CGSize)previewSize error:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  // TODO:
}

- (void)takePhotoSensors:(nonnull NSArray<PigeonSensor *> *)sensors paths:(nonnull NSArray<NSString *> *)paths completion:(nonnull void (^)(NSNumber * _Nullable, FlutterError * _Nullable))completion {
  for (int i = 0; i < [sensors count]; i++) {
    PigeonSensor *sensor = [sensors objectAtIndex:i];
    NSString *path = [paths objectAtIndex:i];
    
    // TODO: take pictures for each sensors
    CameraPictureController *cameraPicture = [[CameraPictureController alloc] initWithPath:path
                                                                               orientation:_motionController.deviceOrientation
                                                                            sensorPosition:sensor.position
                                                                                  location:[_locationController qualifyingFixAt:[NSDate date]]
                                                                         mirrorFrontCamera:_mirrorFrontCamera
                                                                               aspectRatio:_aspectRatio
                                                                                completion:completion
                                                                                  callback:^{
      // If flash mode is always on, restore it back after photo is taken
      if (self->_torchMode == AVCaptureTorchModeOn) {
        [self->_devices.firstObject.device lockForConfiguration:nil];
        [self->_devices.firstObject.device setTorchMode:AVCaptureTorchModeOn];
        [self->_devices.firstObject.device unlockForConfiguration];
      }
      
      completion(@(YES), nil);
    }];
    
    // Create settings instance
    AVCapturePhotoSettings *settings = [AVCapturePhotoSettings photoSettings];
    [settings setHighResolutionPhotoEnabled:YES];
    [self.devices[i].capturePhotoOutput setPhotoSettingsForSceneMonitoring:settings];
    
    [self.devices[i].capturePhotoOutput capturePhotoWithSettings:settings
                                                        delegate:cameraPicture];
  }
}

- (void)captureOutput:(AVCaptureOutput *)output didOutputSampleBuffer:(CMSampleBufferRef)sampleBuffer fromConnection:(AVCaptureConnection *)connection {
  int index = 0;
  for (CameraDeviceInfo *device in _devices) {
    if (device.videoDataOutput == output) {
      [_textures[index] updateBuffer:sampleBuffer];
      if (_onPreviewFrameAvailable) {
        _onPreviewFrameAvailable(@(index));
      }
    }
    
    index++;
  }
}

// === VIDEO CONFIGURATION ===

- (NSArray<VideoConfigurationOption *> *)getSupportedVideoConfigurations {
  // Multi camera does not support video recording — return empty list
  return @[];
}

- (void)setVideoConfiguration:(NSInteger)width height:(NSInteger)height fps:(NSInteger)fps error:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  *error = [FlutterError errorWithCode:@"MULTI_CAMERA_UNSUPPORTED" message:@"video configuration is not supported with multi camera" details:nil];
}

@end
