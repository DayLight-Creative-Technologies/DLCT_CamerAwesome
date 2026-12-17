//
//  LocationController.m
//  camerawesome
//
//  Created by Dimitri Dessus on 07/09/2022.
//

#import "LocationController.h"
#import "LocationFixPolicy.h"

@implementation LocationController {
  BOOL _updating;
}

- (instancetype)init {
  if (self = [super init]) {
    self.locationManager = [[CLLocationManager alloc] init];
    self.locationManager.delegate = self;
    
    self.locationManager.distanceFilter = kCLDistanceFilterNone;
    self.locationManager.desiredAccuracy = kCLLocationAccuracyBest;
  }
  
  return self;
}

- (void)dealloc {
  [self.locationManager stopUpdatingLocation];
}

- (BOOL)isAuthorized {
  CLAuthorizationStatus status = self.locationManager.authorizationStatus;
  return status == kCLAuthorizationStatusAuthorizedAlways || status == kCLAuthorizationStatusAuthorizedWhenInUse;
}

- (BOOL)isPreciseGranted {
  if (![self isAuthorized]) return NO;
  if (@available(iOS 14.0, *)) {
    return self.locationManager.accuracyAuthorization == CLAccuracyAuthorizationFullAccuracy;
  }
  return YES; // Before iOS 14 every grant is precise.
}

- (void)setTaggingEnabled:(BOOL)enabled {
  _taggingEnabled = enabled;
  [self updateRunning];
}

/// Runs location updates exactly while tagging is on and the grant is precise.
- (void)updateRunning {
  BOOL shouldRun = _taggingEnabled && [self isPreciseGranted];
  if (shouldRun && !_updating) {
    [self.locationManager startUpdatingLocation];
    _updating = YES;
  } else if (!shouldRun && _updating) {
    [self.locationManager stopUpdatingLocation];
    _updating = NO;
  }
}

- (nullable CLLocation *)qualifyingFixAt:(NSDate *)captureTime {
  if (!_taggingEnabled) return nil;
  return [LocationFixPolicy qualifyingFix:self.locationManager.location
                              captureTime:captureTime
                           preciseGranted:[self isPreciseGranted]];
}

- (void)requestWhenInUseAuthorizationOnGranted:(OnAuthorizationGranted)granted declined:(OnAuthorizationDeclined)declined {
  // DLCT: each request answers exactly once. A decided status answers now; an undecided one answers on the
  // user's choice (locationManagerDidChangeAuthorization), and later status changes never answer it again.
  if (self.locationManager.authorizationStatus ==  kCLAuthorizationStatusNotDetermined) {
    _grantedBlock = granted;
    _declinedBlock = declined;
    if ([self.locationManager respondsToSelector:@selector(requestWhenInUseAuthorization)]) {
      [self.locationManager requestWhenInUseAuthorization];
    }
  } else if ([self isAuthorized]) {
    granted();
  } else {
    declined();
  }
}

- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
  // DLCT: a revoked or reduced-accuracy grant stops updates; a restored one resumes them while tagging is on.
  [self updateRunning];
  // The callback at creation reports a still-undecided status: the pending request has no answer yet.
  if (manager.authorizationStatus == kCLAuthorizationStatusNotDetermined) return;
  OnAuthorizationGranted granted = _grantedBlock;
  OnAuthorizationDeclined declined = _declinedBlock;
  _grantedBlock = nil;
  _declinedBlock = nil;
  if ([self isAuthorized]) {
    if (granted != nil) granted();
  } else {
    if (declined != nil) declined();
  }
}

@end
