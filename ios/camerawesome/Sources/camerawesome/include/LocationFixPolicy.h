//
//  LocationFixPolicy.h — DLCT: which location fix a capture may carry (2.7.2+dlct.4).
//

#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

/// A fix older than this at capture time never tags a capture.
extern const NSTimeInterval LocationFixPolicyMaxFixAge;
/// A fix less accurate than this (horizontal, metres) never tags a capture.
extern const CLLocationAccuracy LocationFixPolicyMaxHorizontalAccuracy;

@interface LocationFixPolicy : NSObject

/// The fix a capture taken at [captureTime] is tagged with, or nil when none qualifies: the grant must be
/// precise (an approximate grant never tags, whatever the fix), and the fix must exist, carry a valid horizontal
/// accuracy no worse than LocationFixPolicyMaxHorizontalAccuracy, and be no older than LocationFixPolicyMaxFixAge.
/// A capture never waits for a fix and is never tagged with a stale or invalid one (no 0,0 from a nil fix).
+ (nullable CLLocation *)qualifyingFix:(nullable CLLocation *)fix
                           captureTime:(NSDate *)captureTime
                        preciseGranted:(BOOL)preciseGranted;

@end

NS_ASSUME_NONNULL_END
