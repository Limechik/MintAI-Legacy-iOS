#import <UIKit/UIKit.h>

#import "MAMaterialNavigation.h"

@interface MACallNavigationController : MANavigationController
@end

@class MAMessage;
@interface MACallViewController : UIViewController
- (instancetype)initWithHistory:(NSArray *)history
                      onExchange:(void (^)(MAMessage *question, MAMessage *answer))onExchange;
@end
