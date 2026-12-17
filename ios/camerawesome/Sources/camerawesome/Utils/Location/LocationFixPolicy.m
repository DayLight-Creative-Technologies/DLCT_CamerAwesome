//
//  LocationFixPolicy.m — DLCT: which location fix a capture may carry (2.7.2+dlct.4).
//

#import "LocationFixPolicy.h"

const NSTimeInterval LocationFixPolicyMaxFixAge = 60.0;
const CLLocationAccuracy LocationFixPolicyMaxHorizontalAccuracy = 100.0;

@implementation LocationFixPolicy

+ (nullable CLLocation *)qualifyingFix:(nullable CLLocation *)fix
                           captureTime:(NSDate *)captureTime
                        preciseGranted:(BOOL)preciseGranted {
  if (!preciseGranted || fix == nil) return nil;
  // A negative horizontal accuracy marks an invalid coordinate (CLLocation docs).
  if (fix.horizontalAccuracy < 0 || fix.horizontalAccuracy > LocationFixPolicyMaxHorizontalAccuracy) return nil;
  if (!CLLocationCoordinate2DIsValid(fix.coordinate)) return nil;
  NSTimeInterval age = [captureTime timeIntervalSinceDate:fix.timestamp];
  if (age > LocationFixPolicyMaxFixAge) return nil;
  return fix;
}

@end
