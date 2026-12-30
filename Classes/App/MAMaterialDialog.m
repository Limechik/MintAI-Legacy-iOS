#import "MAMaterialDialog.h"
#import "MATheme.h"
#import "MAWindowLayout.h"
#import "MAMaterialMotion.h"
#import <QuartzCore/QuartzCore.h>

@interface MAMaterialDialog ()
@property(nonatomic, strong) UIActionSheet *sheet;
@property(nonatomic, weak) id<UIActionSheetDelegate> recipient;
@property(nonatomic, strong) UIView *panel;
@property(nonatomic, strong) UIScrollView *content;
@property(nonatomic, strong) UILabel *heading;
@property(nonatomic, strong) UILabel *message;
@property(nonatomic, strong) NSArray *actions;
@property(nonatomic, strong) UIButton *dismissButton;
@end

@implementation MAMaterialDialog

+ (BOOL)presentSheet:(UIActionSheet *)sheet message:(NSString *)message from:(UIView *)view {
	MATheme *theme = [MATheme sharedTheme];
	if (!theme.expressive || !view.window) return NO;
	UIViewController *presenter = view.window.rootViewController;
	while (presenter.presentedViewController) presenter = presenter.presentedViewController;
	UIView *host = presenter.view;
	if (!host.window) return NO;
	[host endEditing:YES];
	MAMaterialDialog *dialog = [[self alloc] initWithFrame:host.bounds];
	dialog.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	dialog.accessibilityViewIsModal = YES;
	dialog.backgroundColor = [UIColor colorWithWhite:0 alpha:.44];
	dialog.sheet = sheet;
	dialog.recipient = sheet.delegate;
	[dialog addTarget:dialog action:@selector(cancel) forControlEvents:UIControlEventTouchUpInside];
	dialog.panel = [[UIView alloc] init];
	dialog.panel.backgroundColor = theme.cellBackgroundColor;
	dialog.panel.layer.cornerRadius = 28;
	dialog.panel.clipsToBounds = YES;
	[dialog addSubview:dialog.panel];
	dialog.content = [[UIScrollView alloc] init];
	[dialog.panel addSubview:dialog.content];

	dialog.heading = [dialog label:sheet.title size:21 bold:YES];
	dialog.heading.accessibilityTraits = UIAccessibilityTraitHeader;
	dialog.message = [dialog label:message size:16 bold:NO];
	NSMutableArray *buttons = [NSMutableArray array];
	for (NSInteger i = 0; i < sheet.numberOfButtons; ++i) {
		BOOL dismiss = i == sheet.cancelButtonIndex;
		UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
		button.tag = i;
		button.titleLabel.font = [UIFont boldSystemFontOfSize:15];
		button.titleLabel.adjustsFontSizeToFitWidth = YES;
		button.titleLabel.minimumScaleFactor = .8;
		button.contentEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 14);
		button.layer.cornerRadius = dismiss ? 22 : 14;
		button.backgroundColor = dismiss ? theme.primaryContainerColor : theme.backgroundColor;
		UIColor *ink = dismiss ? theme.onPrimaryContainerColor : theme.primaryTextColor;
		if (i == sheet.destructiveButtonIndex)
			ink = theme.dark ? [UIColor colorWithRed:1 green:.68 blue:.64 alpha:1] :
				[UIColor colorWithRed:.69 green:.09 blue:.12 alpha:1];
		[button setTitleColor:ink forState:UIControlStateNormal];
		[button setTitleColor:[ink colorWithAlphaComponent:.55] forState:UIControlStateHighlighted];
		[button setTitle:[sheet buttonTitleAtIndex:i] forState:UIControlStateNormal];
		[button addTarget:dialog action:@selector(pick:) forControlEvents:UIControlEventTouchUpInside];
		if (dismiss) {
			dialog.dismissButton = button;
			[dialog.panel addSubview:button];
		} else {
			button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
			[dialog.content addSubview:button];
			[buttons addObject:button];
		}
	}
	dialog.actions = buttons;
	[host addSubview:dialog];
	[dialog layoutIfNeeded];
	[MAMaterialMotion reveal:dialog.panel offset:message ? 12 : 32];
	UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, nil);
	return YES;
}

- (UILabel *)label:(NSString *)text size:(CGFloat)size bold:(BOOL)bold {
	if (!text.length) return nil;
	UILabel *label = [[UILabel alloc] init];
	label.backgroundColor = [UIColor clearColor];
	label.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
	label.textColor = bold ? [MATheme sharedTheme].primaryTextColor : [MATheme sharedTheme].secondaryTextColor;
	label.numberOfLines = 0;
	label.text = text;
	[self.content addSubview:label];
	return label;
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGRect safe = CGRectInset(MAUsableBounds(self), 12, 12);
	CGFloat width = MIN(440, safe.size.width);
	CGFloat y = 0;
	if (self.heading) {
		CGSize size = [self.heading sizeThatFits:CGSizeMake(width-48, CGFLOAT_MAX)];
		self.heading.frame = CGRectMake(8, y, width-48, ceil(size.height));
		y = CGRectGetMaxY(self.heading.frame)+14;
	}
	if (self.message) {
		CGSize size = [self.message sizeThatFits:CGSizeMake(width-48, CGFLOAT_MAX)];
		self.message.frame = CGRectMake(8, y, width-48, ceil(size.height));
		y = CGRectGetMaxY(self.message.frame)+4;
	}
	for (UIButton *button in self.actions) {
		button.frame = CGRectMake(0, y, width-32, 48);
		y += 52;
	}
	CGFloat height = MIN(safe.size.height, y+92);
	BOOL bottom = !self.message && safe.size.width < 600;
	self.panel.frame = CGRectMake(floor(CGRectGetMidX(safe)-width/2),
		bottom ? CGRectGetMaxY(safe)-height : floor(CGRectGetMidY(safe)-height/2), width, height);
	self.content.frame = CGRectMake(16, 20, width-32, MAX(0, height-92));
	self.content.contentSize = CGSizeMake(width-32, y);
	CGFloat w = self.message ? 88 : width-32;
	self.dismissButton.frame = CGRectMake(width-16-w, height-60, w, 44);
}

- (void)cancel {
	[self finish:self.sheet.cancelButtonIndex];
}

- (BOOL)accessibilityPerformEscape {
	[self cancel];
	return YES;
}

- (void)pick:(UIButton *)button {
	[self finish:button.tag];
}

- (void)finish:(NSInteger)index {
	if (!self.userInteractionEnabled) return;
	self.userInteractionEnabled = NO;
	UIActionSheet *sheet = self.sheet;
	id<UIActionSheetDelegate> delegate = self.recipient;
	[self removeFromSuperview];
	UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, nil);
	if ([delegate respondsToSelector:@selector(actionSheet:didDismissWithButtonIndex:)])
		[delegate actionSheet:sheet didDismissWithButtonIndex:index];
}
@end

void MAShowMessage(UIView *view, NSString *title, NSString *message) {
	if ([MATheme sharedTheme].expressive && view.window) {
		UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:title delegate:nil
			cancelButtonTitle:@"OK" destructiveButtonTitle:nil otherButtonTitles:nil];
		if ([MAMaterialDialog presentSheet:sheet message:message from:view]) return;
	}
	[[[UIAlertView alloc] initWithTitle:title message:message delegate:nil cancelButtonTitle:@"OK"
		otherButtonTitles:nil] show];
}
