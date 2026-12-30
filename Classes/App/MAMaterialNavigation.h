#import <UIKit/UIKit.h>

// UIKit owns the navigation stack, presentation, insets and transitions.
// The Material controls use the space UIKit already reserved for its bars.
@interface MANavigationController : UINavigationController
@end

@interface MATabBarController : UITabBarController
@end
