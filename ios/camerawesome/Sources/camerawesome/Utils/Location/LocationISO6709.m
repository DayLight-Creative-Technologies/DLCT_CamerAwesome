//
//  LocationISO6709.m — DLCT: a location as the ISO 6709 string a QuickTime movie carries (2.7.2+dlct.4).
//

#import "LocationISO6709.h"

@implementation LocationISO6709

+ (NSString *)stringForLocation:(CLLocation *)location {
  NSString *latLon = [NSString stringWithFormat:@"%+08.4f%+09.4f", location.coordinate.latitude,
                      location.coordinate.longitude];
  // A negative vertical accuracy marks the altitude invalid (CLLocation docs): leave it out.
  if (location.verticalAccuracy >= 0) {
    return [NSString stringWithFormat:@"%@%+.3f/", latLon, location.altitude];
  }
  return [latLon stringByAppendingString:@"/"];
}

@end
