#import <UIKit/UIKit.h>

@protocol MAToggle <NSObject>
@property(nonatomic, getter=isOn) BOOL on;
@end

// Both controls send UIControlEventValueChanged to the original setting.
UIControl<MAToggle> *MANewToggle(void);
