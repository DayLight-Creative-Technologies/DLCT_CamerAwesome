//
//  LocationISO6709.h — DLCT: a location as the ISO 6709 string a QuickTime movie carries (2.7.2+dlct.4).
//

#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LocationISO6709 : NSObject

/// [location] as ISO 6709 the way the iPhone camera writes it into a movie's
/// com.apple.quicktime.location.ISO6709 key: latitude to 4 decimals (±DD.DDDD), longitude to 4 decimals
/// (±DDD.DDDD), altitude in metres to 3 decimals when the altitude is valid, then "/".
/// E.g. "+39.5756-084.1557+250.000/".
+ (NSString *)stringForLocation:(CLLocation *)location;

@end

NS_ASSUME_NONNULL_END
