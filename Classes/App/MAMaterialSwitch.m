#import "MAMaterialSwitch.h"
#import "MAMaterialMotion.h"
#import "MALocalization.h"
#import "MATheme.h"
#import <QuartzCore/QuartzCore.h>

@interface MAMaterialSwitch : UIControl <MAToggle>
@property(nonatomic, getter=isOn) BOOL on;
@property(nonatomic, strong) UIView *track;
@property(nonatomic, strong) UIView *thumb;
@property(nonatomic) CGFloat startX;
@end

UIControl<MAToggle> *MANewToggle(void) {
	if (![MATheme sharedTheme].expressive) return (UIControl<MAToggle> *)[[UISwitch alloc] init];
	return [[MAMaterialSwitch alloc] initWithFrame:CGRectMake(0, 0, 56, 44)];
}

@implementation MAMaterialSwitch
- (instancetype)initWithFrame:(CGRect)frame {
	self = [super initWithFrame:frame];
	if (self) {
		self.isAccessibilityElement = YES;
		_track = [[UIView alloc] initWithFrame:CGRectMake(0, 6, 52, 32)];
		_track.layer.cornerRadius = 16;
		_track.userInteractionEnabled = NO;
		_thumb = [[UIView alloc] init];
		[_track addSubview:_thumb];
		[self addSubview:_track];
		[self paint:NO];
	}
	return self;
}

- (void)paint:(BOOL)animated {
	MATheme *theme = [MATheme sharedTheme];
	self.accessibilityValue = MALocalizedString(self.on ? @"Вкл" : @"Выкл");
	self.accessibilityTraits = UIAccessibilityTraitButton | (self.on ? UIAccessibilityTraitSelected : 0);
	self.track.layer.borderWidth = self.on ? 0 : 2;
	self.track.layer.borderColor = theme.secondaryTextColor.CGColor;
	CGFloat diameter = self.highlighted ? 28 : (self.on ? 24 : 16);
	self.thumb.layer.cornerRadius = diameter/2;
	void (^changes)(void) = ^{
		self.track.backgroundColor = self.on ? theme.accentColor : theme.cellBackgroundColor;
		self.thumb.backgroundColor = self.on ? theme.onAccentColor : theme.secondaryTextColor;
		self.thumb.bounds = CGRectMake(0, 0, diameter, diameter);
		self.thumb.center = CGPointMake(self.on ? 36 : 16, 16);
	};
	if (animated && [MAMaterialMotion enabled]) {
		[UIView animateWithDuration:.19 delay:0 options:UIViewAnimationOptionCurveEaseOut |
			UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
			animations:changes completion:nil];
	} else changes();
}

- (void)setOn:(BOOL)on {
	_on = on;
	[self paint:NO];
}

- (void)commit:(BOOL)on {
	BOOL changed = self.on != on;
	_on = on;
	self.highlighted = NO;
	[self paint:YES];
	if (changed) [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (BOOL)accessibilityActivate {
	[self commit:!self.on];
	return YES;
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
	self.startX = [touch locationInView:self].x;
	self.highlighted = YES;
	[self paint:YES];
	return YES;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
	if (!touch) {
		[self cancelTrackingWithEvent:event];
		return;
	}
	CGPoint point = [touch locationInView:self];
	if (!CGRectContainsPoint(CGRectInset(self.bounds, -22, -10), point)) {
		[self cancelTrackingWithEvent:event];
		return;
	}
	CGFloat dx = point.x - self.startX;
	[self commit:fabs(dx) < 6 ? !self.on : dx > 0];
}

- (void)cancelTrackingWithEvent:(UIEvent *)event {
	[super cancelTrackingWithEvent:event];
	self.highlighted = NO;
	[self paint:YES];
}
@end
