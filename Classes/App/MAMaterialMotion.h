#import <UIKit/UIKit.h>

@interface MAMaterialMotion : NSObject
+ (BOOL)enabled;
+ (void)fade:(UIView *)view;
+ (void)reveal:(UIView *)view offset:(CGFloat)offset;
+ (void)pop:(UIView *)view;
+ (void)slide:(UIView *)view fromOffset:(CGFloat)offset;
+ (void)press:(UIView *)view;
@end
