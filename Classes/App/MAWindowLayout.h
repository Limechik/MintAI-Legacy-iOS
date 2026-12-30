#import <UIKit/UIKit.h>
#import "MAAdaptiveLayout.h"

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 110000
@interface UIView (MAWindowInsets)
@property(nonatomic, readonly) UIEdgeInsets safeAreaInsets;
@end
#endif

static inline CGRect MAUsableBounds(UIView *view) {
	CGRect bounds = view.bounds;
	if ([view respondsToSelector:@selector(safeAreaInsets)]) {
		bounds = UIEdgeInsetsInsetRect(bounds, view.safeAreaInsets);
	}
	return bounds;
}

static inline CGFloat MAVisibleHeight(UIView *view, CGRect area, CGRect keyboardScreenFrame, CGFloat barHeight) {
	if (view.window && !CGRectIsEmpty(keyboardScreenFrame)) {
		CGRect keyboard = [view.window convertRect:keyboardScreenFrame fromWindow:nil];
		CGRect overlap = CGRectIntersection(area, [view convertRect:keyboard fromView:view.window]);
		if (!CGRectIsEmpty(overlap)) {
			return MAKeyboardTop(area.size.height, CGRectGetMinY(overlap) - area.origin.y,
			                    CGRectGetMaxY(overlap) - area.origin.y, barHeight);
		}
	}
	return area.size.height;
}

// UIKit 6–7 требует popover для фототеки на iPad. Камера всегда полноэкранная.
@interface MAPhotoPresenter : NSObject <UIPopoverControllerDelegate>
- (void)showPicker:(UIImagePickerController *)picker inController:(UIViewController *)controller anchor:(UIView *)anchor;
- (void)closePicker:(UIImagePickerController *)picker;
@end

void MAShowSheet(UIActionSheet *sheet, UIView *view, UIView *anchor);
