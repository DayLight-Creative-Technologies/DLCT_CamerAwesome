//
//  LocationController.h
//  camerawesome
//
//  Created by Dimitri Dessus on 07/09/2022.
//

#import <Flutter/Flutter.h>
#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void(^OnAuthorizationDeclined)(void);
typedef void(^OnAuthorizationGranted)(void);

@interface LocationController : NSObject<CLLocationManagerDelegate>

@property (strong, nonatomic, nonnull) CLLocationManager *locationManager;
@property (nonatomic, copy, nullable) OnAuthorizationDeclined declinedBlock;
@property (nonatomic, copy, nullable) OnAuthorizationGranted grantedBlock;
/// DLCT: whether captures are to be tagged with the device's location (setTaggingEnabled:).
@property (nonatomic, readonly) BOOL taggingEnabled;

- (instancetype)init;
- (void)requestWhenInUseAuthorizationOnGranted:(OnAuthorizationGranted)granted declined:(OnAuthorizationDeclined)declined;

/// DLCT (2.7.2+dlct.4): turns location tagging on or off. Location updates run only while tagging is on and the
/// grant is when-in-use (or always) with full accuracy; they stop when tagging is turned off, the grant is revoked
/// or reduced, or the controller is released. Never asks for authorization.
- (void)setTaggingEnabled:(BOOL)enabled;

/// DLCT (2.7.2+dlct.4): the fix a capture (photo, or a video at record start) taken at [captureTime] is tagged
/// with, or nil (LocationFixPolicy). Never waits for a fix.
- (nullable CLLocation *)qualifyingFixAt:(NSDate *)captureTime;

@end

NS_ASSUME_NONNULL_END
