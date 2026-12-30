#import "MAProvider.h"
#import "MAHTTPClient.h"

@interface MAChatStream : NSObject
+ (BOOL)enabled;
+ (void)setEnabled:(BOOL)enabled;
+ (id<MACancellableRequest>)send:(NSMutableURLRequest *)request
                        progress:(MAProviderProgress)progress
                      completion:(MAProviderCompletion)completion
                        fallback:(MAHTTPCompletion)fallback;
@end
