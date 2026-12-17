//
//  LocationFixPolicyTests.m — DLCT: native test of which location fix a capture may carry (LocationFixPolicy).
//
//  Runs on the Mac as Mac Catalyst (no Simulator, no device): ios/camerawesome/Tests/run_location_fix_policy_tests.sh
//

#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import "LocationFixPolicy.h"
#import "LocationISO6709.h"

static int failures = 0;

static void expectFix(CLLocation *actual, CLLocation *expected, NSString *name) {
  if (actual != expected) {
    failures++;
    printf("FAIL %s: expected %s, got %s\n", name.UTF8String, expected == nil ? "no fix" : "the fix",
           actual == nil ? "no fix" : "a fix");
  } else {
    printf("ok   %s\n", name.UTF8String);
  }
}

static void expectString(NSString *actual, NSString *expected, NSString *name) {
  if (![actual isEqualToString:expected]) {
    failures++;
    printf("FAIL %s: expected %s, got %s\n", name.UTF8String, expected.UTF8String, actual.UTF8String);
  } else {
    printf("ok   %s\n", name.UTF8String);
  }
}

static CLLocation *placeAt(double lat, double lon, double altitude, CLLocationAccuracy verticalAccuracy) {
  return [[CLLocation alloc] initWithCoordinate:CLLocationCoordinate2DMake(lat, lon)
                                       altitude:altitude
                             horizontalAccuracy:5
                               verticalAccuracy:verticalAccuracy
                                      timestamp:[NSDate date]];
}

static CLLocation *fixAt(NSDate *timestamp, CLLocationAccuracy accuracy) {
  return [[CLLocation alloc] initWithCoordinate:CLLocationCoordinate2DMake(39.5756, -84.1557)
                                       altitude:250
                             horizontalAccuracy:accuracy
                               verticalAccuracy:10
                                      timestamp:timestamp];
}

int main(void) {
  @autoreleasepool {
    NSDate *capture = [NSDate dateWithTimeIntervalSince1970:1800000000];

    CLLocation *fresh = fixAt([capture dateByAddingTimeInterval:-5], 12);
    expectFix([LocationFixPolicy qualifyingFix:fresh captureTime:capture preciseGranted:YES], fresh,
              @"fresh accurate fix with a precise grant tags the capture");
    expectFix([LocationFixPolicy qualifyingFix:fresh captureTime:capture preciseGranted:NO], nil,
              @"an approximate grant never tags, whatever the fix");
    expectFix([LocationFixPolicy qualifyingFix:nil captureTime:capture preciseGranted:YES], nil,
              @"no fix yet: no location (never 0,0)");

    CLLocation *atAgeLimit = fixAt([capture dateByAddingTimeInterval:-60], 12);
    expectFix([LocationFixPolicy qualifyingFix:atAgeLimit captureTime:capture preciseGranted:YES], atAgeLimit,
              @"a fix exactly 60 s old still qualifies");
    CLLocation *stale = fixAt([capture dateByAddingTimeInterval:-60.5], 12);
    expectFix([LocationFixPolicy qualifyingFix:stale captureTime:capture preciseGranted:YES], nil,
              @"a fix older than 60 s is stale");

    CLLocation *atAccuracyLimit = fixAt([capture dateByAddingTimeInterval:-1], 100);
    expectFix([LocationFixPolicy qualifyingFix:atAccuracyLimit captureTime:capture preciseGranted:YES], atAccuracyLimit,
              @"a fix accurate to exactly 100 m qualifies");
    CLLocation *coarse = fixAt([capture dateByAddingTimeInterval:-1], 100.5);
    expectFix([LocationFixPolicy qualifyingFix:coarse captureTime:capture preciseGranted:YES], nil,
              @"a fix less accurate than 100 m is refused");
    CLLocation *invalid = fixAt([capture dateByAddingTimeInterval:-1], -1);
    expectFix([LocationFixPolicy qualifyingFix:invalid captureTime:capture preciseGranted:YES], nil,
              @"a fix with an invalid (negative) accuracy is refused");

    CLLocation *afterShutter = fixAt([capture dateByAddingTimeInterval:2], 12);
    expectFix([LocationFixPolicy qualifyingFix:afterShutter captureTime:capture preciseGranted:YES], afterShutter,
              @"a fix stamped just after the shutter qualifies");

    // ISO 6709 as the iPhone camera writes com.apple.quicktime.location.ISO6709.
    expectString([LocationISO6709 stringForLocation:placeAt(39.575581, -84.155667, 250.4, 3)], @"+39.5756-084.1557+250.400/",
                 @"ISO 6709: north-west with altitude");
    expectString([LocationISO6709 stringForLocation:placeAt(-33.8568, 151.2153, -2.5, 3)], @"-33.8568+151.2153-2.500/",
                 @"ISO 6709: south-east with a negative altitude");
    expectString([LocationISO6709 stringForLocation:placeAt(5.1, 7.25, 100, -1)], @"+05.1000+007.2500/",
                 @"ISO 6709: invalid altitude is left out, degrees zero-padded");
  }
  if (failures > 0) {
    printf("%d failure(s)\n", failures);
    return 1;
  }
  printf("all passed\n");
  return 0;
}
