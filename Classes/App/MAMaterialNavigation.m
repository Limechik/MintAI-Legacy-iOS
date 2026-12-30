#import "MAMaterialNavigation.h"
#import "MAMaterialDialog.h"
#import "MATheme.h"
#import "MALocalization.h"
#import "MAMaterialMotion.h"
#import "MAWindowLayout.h"
#import "MAProviderRegistry.h"
#import <QuartzCore/QuartzCore.h>

static UILabel *MALabel(CGFloat size) {
	UILabel *label = [[UILabel alloc] init];
	label.font = [UIFont boldSystemFontOfSize:size];
	label.backgroundColor = [UIColor clearColor];
	label.lineBreakMode = NSLineBreakByTruncatingTail;
	return label;
}

// Keep the entire 44 pt row tappable even when the visible chip is smaller.
@interface MAHeaderButton : UIControl
@property(nonatomic, strong) UIView *surface;
@property(nonatomic, strong) UILabel *caption;
@property(nonatomic, assign) BOOL plus;
@property(nonatomic, assign) BOOL dropdown;
@end

@implementation MAHeaderButton
- (instancetype)initWithFrame:(CGRect)frame {
	self = [super initWithFrame:frame];
	if (self) {
		self.isAccessibilityElement = YES;
		self.accessibilityTraits = UIAccessibilityTraitButton;
		_surface = [[UIView alloc] init];
		_surface.userInteractionEnabled = NO;
		[self addSubview:_surface];
		_caption = MALabel(14);
		_caption.textAlignment = NSTextAlignmentCenter;
		[_surface addSubview:_caption];
	}
	return self;
}

- (void)setHighlighted:(BOOL)highlighted {
	[super setHighlighted:highlighted];
	self.alpha = highlighted ? .65 : (self.enabled ? 1 : .4);
	if (highlighted) [MAMaterialMotion press:self];
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGFloat height = MIN(36, CGRectGetHeight(self.bounds) - 4);
	CGFloat width = self.caption.text.length ? CGRectGetWidth(self.bounds) : height;
	self.surface.frame = CGRectMake(floor((CGRectGetWidth(self.bounds)-width)/2),
		floor((CGRectGetHeight(self.bounds)-height)/2), width, height);
	self.surface.layer.cornerRadius = self.plus ? 12 : height/2;
	self.caption.frame = CGRectMake(8, 0, MAX(0, width - (self.dropdown ? 32 : 16)), height);
}
@end

// The graphic lives on the surface, in front of its fill.
static UIImage *MAHeaderIcon(BOOL plus, BOOL dropdown, UIColor *color) {
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), NO, 0);
	UIBezierPath *path = [UIBezierPath bezierPath];
	path.lineCapStyle = kCGLineCapRound;
	path.lineJoinStyle = kCGLineJoinRound;
	path.lineWidth = 2.2;
	if (dropdown) {
		[path moveToPoint:CGPointMake(8, 10)];
		[path addLineToPoint:CGPointMake(12, 14)];
		[path addLineToPoint:CGPointMake(16, 10)];
	} else {
		[path moveToPoint:CGPointMake(5, 12)];
		[path addLineToPoint:CGPointMake(19, 12)];
		if (plus) {
			[path moveToPoint:CGPointMake(12, 5)];
			[path addLineToPoint:CGPointMake(12, 19)];
		} else {
			[path moveToPoint:CGPointMake(12, 5)];
			[path addLineToPoint:CGPointMake(5, 12)];
			[path addLineToPoint:CGPointMake(12, 19)];
		}
	}
	[color setStroke];
	[path stroke];
	UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	return image;
}

@interface MAMaterialHeader : UIView
@property(nonatomic, weak) UINavigationController *stack;
@property(nonatomic, strong) UILabel *heading;
@property(nonatomic, strong) MAHeaderButton *leading;
@property(nonatomic, strong) MAHeaderButton *trailing;
@property(nonatomic, strong) UIImageView *leftIcon;
@property(nonatomic, strong) UIImageView *arrow;
@property(nonatomic, assign) CGFloat rowHeight;
@property(nonatomic, assign) NSInteger colors;
@end

@implementation MAMaterialHeader
- (instancetype)initWithFrame:(CGRect)frame {
	self = [super initWithFrame:frame];
	if (self) {
		_heading = MALabel(20);
		_heading.accessibilityTraits = UIAccessibilityTraitHeader;
		_heading.adjustsFontSizeToFitWidth = YES;
		_heading.minimumScaleFactor = .78;
		[self addSubview:_heading];
		_leading = [[MAHeaderButton alloc] initWithFrame:CGRectZero];
		_trailing = [[MAHeaderButton alloc] initWithFrame:CGRectZero];
		_leftIcon = [[UIImageView alloc] init];
		_arrow = [[UIImageView alloc] init];
		[_leading.surface addSubview:_leftIcon];
		[_trailing.surface addSubview:_arrow];
		for (MAHeaderButton *button in @[_leading, _trailing]) {
			[button addTarget:self action:@selector(invoke:) forControlEvents:UIControlEventTouchUpInside];
			[self addSubview:button];
		}
	}
	return self;
}

- (void)invoke:(MAHeaderButton *)sender {
	UINavigationItem *item = self.stack.topViewController.navigationItem;
	UIBarButtonItem *action = sender == self.leading ? item.leftBarButtonItem : item.rightBarButtonItem;
	if (!action && sender == self.leading) {
		[self.stack popViewControllerAnimated:YES];
	} else if (action.enabled && action.action && action.target) {
		[[UIApplication sharedApplication] sendAction:action.action to:action.target from:action forEvent:nil];
	}
}

- (void)refresh {
	MATheme *theme = [MATheme sharedTheme];
	UINavigationItem *item = self.stack.topViewController.navigationItem;
	UIBarButtonItem *left = item.leftBarButtonItem;
	UIBarButtonItem *right = item.rightBarButtonItem;
	BOOL plus = [left.title isEqualToString:@"+"];
	BOOL provider = right && right.action == NSSelectorFromString(@"showProviderPicker");
	NSString *name = provider ? [MAProviderRegistry sharedRegistry].activeProvider.displayName : nil;
	NSString *title = item.title ?: @"";
	if (name.length && [title hasSuffix:[@" — " stringByAppendingString:name]])
		title = [title substringToIndex:title.length - name.length - 3];
	self.heading.text = title;
	self.leading.hidden = !left && (self.stack.viewControllers.count < 2 || item.hidesBackButton);
	self.leading.plus = plus;
	self.leading.accessibilityLabel = left.accessibilityLabel ?: left.title ?: MALocalizedString(@"Назад");
	self.trailing.hidden = !right;
	self.trailing.dropdown = provider;
	self.trailing.caption.text = name.length ? name : right.title;
	self.trailing.accessibilityLabel = right.title;
	self.trailing.accessibilityValue = name;
	self.trailing.enabled = right.enabled;
	self.trailing.alpha = right.enabled ? 1 : .4;
	self.arrow.hidden = !provider;
	NSInteger colors = 1 + (theme.dark ? 2 : 0) + (plus ? 1 : 0);
	if (colors != self.colors) {
		self.colors = colors;
		self.backgroundColor = theme.backgroundColor;
		self.heading.textColor = theme.primaryTextColor;
		self.leading.surface.backgroundColor = plus ? theme.primaryContainerColor : [UIColor clearColor];
		self.leftIcon.image = MAHeaderIcon(plus, NO, plus ? theme.onPrimaryContainerColor : theme.primaryTextColor);
		self.trailing.surface.backgroundColor = theme.cellBackgroundColor;
		self.trailing.caption.textColor = theme.accentColor;
		self.arrow.image = MAHeaderIcon(NO, YES, theme.accentColor);
	}
	[self setNeedsLayout];
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGRect safe = MAUsableBounds(self);
	CGFloat width = CGRectGetWidth(safe);
	CGFloat pad = width >= 600 ? 16 : 8;
	CGFloat y = CGRectGetHeight(self.bounds) - self.rowHeight;
	CGFloat x = safe.origin.x + pad;
	self.leading.frame = CGRectMake(x, y, 44, self.rowHeight);
	if (!self.leading.hidden) x += 52;
	else x += 8;
	CGFloat end = CGRectGetMaxX(safe) - pad;
	CGFloat preferred = [self.trailing.caption sizeThatFits:CGSizeMake(220, 36)].width + (self.trailing.dropdown ? 40 : 24);
	CGFloat button = MAHeaderActionWidth(width, preferred);
	self.trailing.frame = CGRectMake(end-button, y, button, self.rowHeight);
	if (!self.trailing.hidden) end -= button + 10;
	self.heading.frame = CGRectMake(x, y, MAX(0, end-x), self.rowHeight);
	for (MAHeaderButton *b in @[self.leading, self.trailing]) {
		[b setNeedsLayout];
		[b layoutIfNeeded];
	}
	CGRect box = self.leading.surface.bounds;
	self.leftIcon.frame = CGRectMake(CGRectGetMidX(box)-12, CGRectGetMidY(box)-12, 24, 24);
	box = self.trailing.surface.bounds;
	self.arrow.frame = CGRectMake(CGRectGetMaxX(box)-28, CGRectGetMidY(box)-12, 24, 24);
}
@end

@interface MANavigationController () <UINavigationControllerDelegate>
@property(nonatomic, strong) MAMaterialHeader *materialHeader;
@end

@implementation MANavigationController
- (void)viewDidLoad {
	[super viewDidLoad];
	self.delegate = self;
	[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshBars:)
		name:MAThemeDidChangeNotification object:nil];
	[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshBars:)
		name:MALanguageDidChangeNotification object:nil];
}

- (void)dealloc {
	[[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)refreshBars:(NSNotification *)note {
	[self.view setNeedsLayout];
}

- (void)navigationController:(UINavigationController *)nav willShowViewController:(UIViewController *)page animated:(BOOL)animated {
	[self.view setNeedsLayout];
	[self.tabBarController.view setNeedsLayout];
	if (animated) [MAMaterialMotion fade:self.materialHeader];
}

- (void)navigationController:(UINavigationController *)nav didShowViewController:(UIViewController *)page animated:(BOOL)animated {
	[self.view setNeedsLayout];
	[self.tabBarController.view setNeedsLayout];
}

- (void)viewDidLayoutSubviews {
	[super viewDidLayoutSubviews];
	UINavigationBar *bar = self.navigationBar;
	if (![MATheme sharedTheme].expressive) {
		if (self.materialHeader) {
			[self.materialHeader removeFromSuperview];
			self.materialHeader = nil;
			bar.alpha = 1;
			bar.accessibilityElementsHidden = NO;
		}
		return;
	}
	if (!self.materialHeader) {
		self.materialHeader = [[MAMaterialHeader alloc] initWithFrame:CGRectZero];
		self.materialHeader.stack = self;
		[self.view addSubview:self.materialHeader];
	}
	bar.alpha = 0;
	bar.accessibilityElementsHidden = YES;
	CGRect rect = [bar convertRect:bar.bounds toView:self.view];
	self.materialHeader.hidden = self.navigationBarHidden || bar.hidden || CGRectIsEmpty(rect) || CGRectGetMaxY(rect) <= 0;
	if (!self.materialHeader.hidden) {
		self.materialHeader.rowHeight = MIN(44, rect.size.height);
		self.materialHeader.frame = CGRectMake(0, 0, self.view.bounds.size.width, CGRectGetMaxY(rect));
		[self.materialHeader refresh];
		UIView *front = self.view.subviews.lastObject;
		if (front != self.materialHeader && ![front isKindOfClass:[MAMaterialDialog class]])
			[self.view bringSubviewToFront:self.materialHeader];
	}
}
@end

// Bottom destinations use the app's original silhouettes as alpha masks.
static UIImage *MATabIcon(NSString *asset, UIColor *color) {
	UIImage *mask = [UIImage imageNamed:asset];
	if (!mask) return nil;
	CGSize size = mask.size;
	UIGraphicsBeginImageContextWithOptions(size, NO, 0);
	[mask drawAtPoint:CGPointZero];
	[color setFill];
	UIRectFillUsingBlendMode((CGRect){CGPointZero, size}, kCGBlendModeSourceIn);
	UIImage *icon = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	return icon;
}

@interface MADestination : UIControl
@property(nonatomic, strong) UIImageView *icon;
@property(nonatomic, strong) UILabel *label;
@property(nonatomic, assign) BOOL wide;
@end

@implementation MADestination
- (instancetype)initWithFrame:(CGRect)frame {
	self = [super initWithFrame:frame];
	if (self) {
		self.isAccessibilityElement = YES;
		_icon = [[UIImageView alloc] init];
		_icon.contentMode = UIViewContentModeScaleAspectFit;
		_label = MALabel(11);
		_label.adjustsFontSizeToFitWidth = YES;
		_label.minimumScaleFactor = .85;
		_label.textAlignment = NSTextAlignmentCenter;
		[self addSubview:_icon];
		[self addSubview:_label];
	}
	return self;
}

- (void)setHighlighted:(BOOL)highlighted {
	[super setHighlighted:highlighted];
	self.alpha = highlighted ? .65 : 1;
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGFloat mid = floor(CGRectGetMidX(self.bounds));
	CGFloat h = self.bounds.size.height;
	BOOL wide = self.wide;
	self.label.font = [UIFont boldSystemFontOfSize:wide ? 14 : 11];
	if (wide) {
		CGFloat text = MIN(112, ceil([self.label sizeThatFits:CGSizeMake(112, h)].width));
		CGFloat x = mid - floor((text+34)/2);
		self.icon.frame = CGRectMake(x, floor((h-24)/2), 24, 24);
		self.label.frame = CGRectMake(x+34, 0, text, h);
	} else {
		self.icon.frame = CGRectMake(mid-11, 5, 22, 22);
		self.label.frame = CGRectMake(3, 30, self.bounds.size.width-6, MAX(0, h-31));
	}
}
@end

@interface MAMaterialTabs : UIView
@property(nonatomic, weak) UITabBarController *owner;
@property(nonatomic, strong) UIView *highlight;
@property(nonatomic, strong) NSArray *buttons;
@property(nonatomic, assign) NSInteger current;
@end

@implementation MAMaterialTabs
- (instancetype)initWithFrame:(CGRect)frame {
	self = [super initWithFrame:frame];
	if (self) {
		_current = -1;
		_highlight = [[UIView alloc] init];
		_highlight.userInteractionEnabled = NO;
		[self addSubview:_highlight];
		NSMutableArray *buttons = [NSMutableArray array];
		for (NSInteger i = 0; i < 3; i++) {
			MADestination *button = [[MADestination alloc] initWithFrame:CGRectZero];
			button.tag = i;
			[button addTarget:self action:@selector(choose:) forControlEvents:UIControlEventTouchUpInside];
			[self addSubview:button];
			[buttons addObject:button];
		}
		_buttons = buttons;
	}
	return self;
}

- (void)updateAppearance {
	MATheme *theme = [MATheme sharedTheme];
	self.backgroundColor = theme.cellBackgroundColor;
	self.highlight.backgroundColor = theme.primaryContainerColor;
	NSArray *names = @[@"Чат", @"История", @"Настройки"];
	NSArray *assets = @[@"tab-chat", @"tab-history", @"tab-settings"];
	for (MADestination *button in self.buttons) {
		button.label.text = MALocalizedString(names[button.tag]);
		button.accessibilityLabel = button.label.text;
		button.icon.image = MATabIcon(assets[button.tag], theme.secondaryTextColor);
		button.icon.highlightedImage = MATabIcon(assets[button.tag], theme.onPrimaryContainerColor);
	}
	self.current = -1;
	[self selectIndex:self.owner.selectedIndex animated:NO];
}

- (void)choose:(MADestination *)sender {
	UITabBarController *owner = self.owner;
	if ((NSUInteger)sender.tag >= owner.viewControllers.count) return;
	UIViewController *next = owner.viewControllers[sender.tag];
	if (owner.selectedViewController == next) {
		if ([next isKindOfClass:[UINavigationController class]]) {
			[(UINavigationController *)next popToRootViewControllerAnimated:YES];
		}
		return;
	}
	id<UITabBarControllerDelegate> delegate = owner.delegate;
	if ([delegate respondsToSelector:@selector(tabBarController:shouldSelectViewController:)] &&
		![delegate tabBarController:owner shouldSelectViewController:next]) return;
	[self selectIndex:sender.tag animated:YES];
	owner.selectedViewController = next;
	if ([delegate respondsToSelector:@selector(tabBarController:didSelectViewController:)])
		[delegate tabBarController:owner didSelectViewController:next];
}

- (void)selectIndex:(NSUInteger)index animated:(BOOL)animated {
	if (index >= self.buttons.count || self.current == (NSInteger)index) return;
	CGFloat from = self.highlight.center.x;
	self.current = index;
	MATheme *theme = [MATheme sharedTheme];
	for (MADestination *button in self.buttons) {
		BOOL active = button.tag == self.current;
		button.icon.highlighted = active;
		button.label.textColor = active ? theme.primaryTextColor : theme.secondaryTextColor;
		button.accessibilityTraits = UIAccessibilityTraitButton | (active ? UIAccessibilityTraitSelected : 0);
		if (active && animated) [MAMaterialMotion pop:button.icon];
	}
	[self setNeedsLayout];
	if (animated) {
		[self layoutIfNeeded];
		[MAMaterialMotion slide:self.highlight fromOffset:from - self.highlight.center.x];
	}
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGRect safe = MAUsableBounds(self);
	CGFloat height = MIN(49, safe.size.height);
	BOOL wide = safe.size.width >= 600;
	for (MADestination *button in self.buttons) {
		if (button.wide != wide) {
			button.wide = wide;
			[button setNeedsLayout];
		}
		CGFloat x = MATabBoundary(safe.size.width, button.tag);
		CGFloat w = MATabBoundary(safe.size.width, button.tag+1) - x;
		button.frame = CGRectMake(safe.origin.x+x, safe.origin.y, w, height);
		if (button.tag == self.current) {
			CGFloat width = wide ? 164 : 64;
			CGFloat h = wide ? 40 : 28;
			self.highlight.frame = CGRectMake(floor(CGRectGetMidX(button.frame)-width/2),
				safe.origin.y + (wide ? floor((height-h)/2) : 2), width, h);
			self.highlight.layer.cornerRadius = h/2;
		}
	}
}
@end

@interface MATabBarController ()
@property(nonatomic, strong) MAMaterialTabs *materialTabs;
@end

@implementation MATabBarController
- (UIViewController *)childViewControllerForStatusBarStyle {
	return nil;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
	return [MATheme statusBarStyleForDarkBackground:[MATheme sharedTheme].dark];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appearanceChanged:)
		name:MAThemeDidChangeNotification object:nil];
	[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appearanceChanged:)
		name:MALanguageDidChangeNotification object:nil];
}

- (void)dealloc {
	[[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)appearanceChanged:(NSNotification *)note {
	[self.materialTabs updateAppearance];
	[self.view setNeedsLayout];
}

- (void)viewDidLayoutSubviews {
	[super viewDidLayoutSubviews];
	UITabBar *bar = self.tabBar;
	if (![MATheme sharedTheme].expressive) {
		if (self.materialTabs) {
			[self.materialTabs removeFromSuperview];
			self.materialTabs = nil;
			bar.alpha = 1;
			bar.accessibilityElementsHidden = NO;
		}
		return;
	}
	if (!self.materialTabs) {
		self.materialTabs = [[MAMaterialTabs alloc] initWithFrame:CGRectZero];
		self.materialTabs.owner = self;
		[self.view addSubview:self.materialTabs];
		[self.materialTabs updateAppearance];
	}
	bar.alpha = 0;
	bar.accessibilityElementsHidden = YES;
	UIViewController *page = self.selectedViewController;
	if ([page isKindOfClass:[UINavigationController class]]) page = ((UINavigationController *)page).topViewController;
	self.materialTabs.hidden = bar.hidden || page.hidesBottomBarWhenPushed;
	self.materialTabs.frame = [bar convertRect:bar.bounds toView:self.view];
	[self.materialTabs selectIndex:self.selectedIndex animated:NO];
	UIView *front = self.view.subviews.lastObject;
	if (front != self.materialTabs && ![front isKindOfClass:[MAMaterialDialog class]])
		[self.view bringSubviewToFront:self.materialTabs];
}
@end
