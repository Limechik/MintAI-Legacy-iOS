#import <UIKit/UIKit.h>

@interface MAMaterialDialog : UIControl
+ (BOOL)presentSheet:(UIActionSheet *)sheet message:(NSString *)message from:(UIView *)view;
@end

void MAShowMessage(UIView *view, NSString *title, NSString *message);
