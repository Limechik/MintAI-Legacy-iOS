#import "MAWindowLayout.h"
#import "MAMaterialDialog.h"

static CGRect MAAnchorRect(UIView *view, UIView *anchor) {
	if (anchor && anchor.window == view.window) {
		CGRect target = CGRectIntersection(view.bounds, [anchor convertRect:anchor.bounds toView:view]);
		if (!CGRectIsEmpty(target)) return target;
	}
	return CGRectMake(CGRectGetMidX(view.bounds), CGRectGetMidY(view.bounds), 1, 1);
}

void MAShowSheet(UIActionSheet *sheet, UIView *view, UIView *anchor) {
	if ([MAMaterialDialog presentSheet:sheet message:nil from:view]) return;
	if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad)
		[sheet showFromRect:MAAnchorRect(view, anchor) inView:view animated:YES];
	else
		[sheet showInView:view];
}

@interface MAPhotoPresenter ()
@property(nonatomic, strong) UIPopoverController *popover;
@property(nonatomic, weak) UIView *host;
@property(nonatomic, weak) UIView *anchor;
@end

@implementation MAPhotoPresenter
- (void)showPicker:(UIImagePickerController *)picker inController:(UIViewController *)controller anchor:(UIView *)anchor {
	if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPad || picker.sourceType == UIImagePickerControllerSourceTypeCamera) {
		picker.modalPresentationStyle = UIModalPresentationFullScreen;
		[controller presentViewController:picker animated:YES completion:nil];
		return;
	}
	self.host = controller.view;
	self.anchor = anchor;
	self.popover = [[UIPopoverController alloc] initWithContentViewController:picker];
	self.popover.delegate = self;
	[self.popover presentPopoverFromRect:MAAnchorRect(self.host, anchor) inView:self.host
		permittedArrowDirections:UIPopoverArrowDirectionAny animated:YES];
}

- (void)popoverController:(UIPopoverController *)popoverController willRepositionPopoverToRect:(inout CGRect *)rect inView:(inout UIView **)view {
	if (self.host) {
		*view = self.host;
		*rect = MAAnchorRect(self.host, self.anchor);
	}
}

- (void)popoverControllerDidDismissPopover:(UIPopoverController *)popoverController {
	self.popover = nil;
}

- (void)closePicker:(UIImagePickerController *)picker {
	if (self.popover) {
		[self.popover dismissPopoverAnimated:YES];
		self.popover = nil;
	} else {
		[picker dismissViewControllerAnimated:YES completion:nil];
	}
}
@end
