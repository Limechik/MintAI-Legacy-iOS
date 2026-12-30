#import "MATheme.h"

// Срез armv7 собирается с SDK 6.1, но запускается и на iOS 7–10.
// Наличие этих методов проверяем на устройстве до вызова.
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
@interface UIViewController (MAIOS7)
- (void)setNeedsStatusBarAppearanceUpdate;
@end
@interface UINavigationBar (MAIOS7)
@property(nonatomic, strong) UIColor *barTintColor;
@end
@interface UITabBar (MAIOS7)
@property(nonatomic, strong) UIColor *barTintColor;
@property(nonatomic) UIBarStyle barStyle;
@property(nonatomic, getter=isTranslucent) BOOL translucent;
@end
@interface UISearchBar (MAIOS7)
@property(nonatomic, strong) UIColor *barTintColor;
@end
#endif

NSString *const MAThemeDidChangeNotification = @"MAThemeDidChangeNotification";

static NSString *const kThemeDarkDefaultsKey = @"MAInterfaceThemeDark";
static NSString *const kExpressiveDefaultsKey = @"MAExpressiveStyle";

static UIColor *MAWhite(CGFloat white) {
	return [UIColor colorWithWhite:white alpha:1.0];
}

static UIColor *MARGB(CGFloat red, CGFloat green, CGFloat blue) {
	return [UIColor colorWithRed:red / 255.0 green:green / 255.0 blue:blue / 255.0 alpha:1.0];
}

@implementation MATheme

+ (instancetype)sharedTheme {
	static MATheme *shared = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		shared = [[MATheme alloc] init];
	});
	return shared;
}

- (BOOL)isDark {
	return [[NSUserDefaults standardUserDefaults] boolForKey:kThemeDarkDefaultsKey];
}

- (BOOL)isExpressive {
	return [[NSUserDefaults standardUserDefaults] boolForKey:kExpressiveDefaultsKey];
}

- (void)setExpressive:(BOOL)expressive {
	if (expressive == self.expressive) return;
	[self saveAppearanceFlag:expressive key:kExpressiveDefaultsKey];
}

- (void)setDark:(BOOL)dark {
	if (dark == self.dark) return;

	[self saveAppearanceFlag:dark key:kThemeDarkDefaultsKey];
}

- (void)saveAppearanceFlag:(BOOL)value key:(NSString *)key {
	NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
	[defaults setBool:value forKey:key];
	[defaults synchronize];

	[self applyAppearanceProxies];
	[[NSNotificationCenter defaultCenter] postNotificationName:MAThemeDidChangeNotification object:self];
}

#pragma mark - Цвета (светлая → прежние значения приложения)

- (UIColor *)accentColor {
	if (self.expressive) return self.dark ? MARGB(104, 221, 186) : MARGB(0, 106, 82);
	return MARGB(62, 180, 137);
}

- (UIColor *)onAccentColor {
	return self.dark ? MARGB(0, 56, 42) : [UIColor whiteColor];
}

- (UIColor *)primaryContainerColor {
	return self.dark ? MARGB(0, 82, 63) : MARGB(155, 246, 213);
}

- (UIColor *)onPrimaryContainerColor {
	return self.dark ? MARGB(155, 246, 213) : MARGB(0, 61, 45);
}

- (UIColor *)tertiaryContainerColor {
	return self.dark ? MARGB(65, 66, 113) : MARGB(226, 224, 255);
}

- (UIColor *)onTertiaryContainerColor {
	return self.dark ? MARGB(229, 226, 255) : MARGB(51, 52, 98);
}

- (UIColor *)actionColor {
	if (self.expressive) return self.accentColor;
	return self.dark ? MARGB(89, 201, 156) : [UIColor colorWithRed:0.0 green:0.48 blue:1.0 alpha:1.0];
}

- (UIColor *)navigationBarTintColor {
	return self.dark ? MAWhite(0.16) : self.accentColor;
}

- (UIColor *)barBackgroundColor {
	if (self.expressive) return self.backgroundColor;
	return self.dark ? MAWhite(0.13) : MAWhite(0.98);
}

- (UIColor *)barButtonColor {
	if (self.expressive) return self.accentColor;
	return self.dark ? self.actionColor : MARGB(23, 128, 95);
}

- (UIColor *)backgroundColor {
	if (self.expressive) return self.dark ? MARGB(14, 21, 19) : MARGB(245, 251, 247);
	return self.dark ? MAWhite(0.08) : [UIColor whiteColor];
}

- (UIColor *)groupedBackgroundColor {
	if (self.expressive) return self.backgroundColor;
	return self.dark ? MAWhite(0.08) : [UIColor groupTableViewBackgroundColor];
}

- (UIColor *)cellBackgroundColor {
	if (self.expressive) return self.dark ? MARGB(29, 39, 36) : MARGB(231, 241, 235);
	return self.dark ? MAWhite(0.14) : [UIColor whiteColor];
}

- (UIColor *)cellSelectedColor {
	if (self.expressive) return self.primaryContainerColor;
	return self.dark ? MAWhite(0.24) : MAWhite(0.85);
}

- (UIColor *)separatorColor {
	if (self.expressive) return self.dark ? MARGB(63, 76, 71) : MARGB(197, 211, 204);
	return self.dark ? MAWhite(0.27) : MAWhite(0.67);
}

- (UIColor *)primaryTextColor {
	if (self.expressive) return self.dark ? MARGB(223, 233, 227) : MARGB(22, 30, 27);
	return self.dark ? MAWhite(0.95) : [UIColor blackColor];
}

- (UIColor *)secondaryTextColor {
	if (self.expressive) return self.dark ? MARGB(185, 204, 195) : MARGB(63, 81, 73);
	return self.dark ? MAWhite(0.62) : MAWhite(0.5);
}

- (UIColor *)placeholderTextColor {
	if (self.expressive) return self.secondaryTextColor;
	return self.dark ? MAWhite(0.42) : MAWhite(0.7);
}

- (UIColor *)groupedHeaderTextColor {
	if (self.expressive) return self.accentColor;
	return self.dark ? MAWhite(0.62) : MARGB(76, 86, 108); // как у штатных подписей grouped-таблицы iOS 6
}

- (UIColor *)groupedHeaderShadowColor {
	if (self.expressive) return [UIColor clearColor];
	return self.dark ? [UIColor clearColor] : [UIColor whiteColor];
}

- (UIColor *)inputBarColor {
	if (self.expressive) return self.backgroundColor;
	return self.dark ? MAWhite(0.13) : MAWhite(0.95);
}

- (UIColor *)inputBarBorderColor {
	if (self.expressive) return self.separatorColor;
	return self.dark ? MAWhite(0.25) : MAWhite(0.8);
}

- (UIColor *)thumbnailPlaceholderColor {
	if (self.expressive) return self.cellBackgroundColor;
	return self.dark ? MAWhite(0.22) : MAWhite(0.85);
}

+ (UIStatusBarStyle)statusBarStyleForDarkBackground:(BOOL)dark {
	if (!dark) return UIStatusBarStyleDefault;
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
	// UIKit запрашивает preferredStatusBarStyle с iOS 7. В SDK 6.1 нового имени ещё нет.
	return (UIStatusBarStyle)1; // UIStatusBarStyleLightContent
#else
	return UIStatusBarStyleLightContent;
#endif
}

- (UIKeyboardAppearance)keyboardAppearance {
	return self.dark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault; // «Alert» — тёмная клавиатура iOS 6
}

#pragma mark - Помощники

- (NSString *)reuseIdentifierWithBase:(NSString *)base {
	if (self.expressive) base = [base stringByAppendingString:@"-m3"];
	return self.dark ? [base stringByAppendingString:@"-dark"] : base;
}

- (void)styleActionSheet:(UIActionSheet *)sheet {
	if (self.dark) sheet.actionSheetStyle = UIActionSheetStyleBlackOpaque;
}

- (void)applyAppearanceProxies {
	UINavigationBar *bar = [UINavigationBar appearance];
	if ([UINavigationBar instancesRespondToSelector:@selector(setBarTintColor:)]) {
		bar.barTintColor = self.barBackgroundColor;
		bar.titleTextAttributes = @{NSForegroundColorAttributeName: self.primaryTextColor};
	} else {
		bar.tintColor = self.navigationBarTintColor;
	}
}

- (void)applyToSearchBar:(UISearchBar *)bar {
	bar.barStyle = self.dark ? UIBarStyleBlack : UIBarStyleDefault;
	if ([bar respondsToSelector:@selector(setBarTintColor:)]) {
		bar.barTintColor = self.barBackgroundColor;
		bar.tintColor = self.barButtonColor;
	} else {
		bar.tintColor = self.navigationBarTintColor;
	}
}

- (void)applyToTabBarController:(UITabBarController *)tabBarController {
	UITabBar *tabBar = tabBarController.tabBar;
	UIBarStyle style = self.dark ? UIBarStyleBlack : UIBarStyleDefault;
	// MAMaterialTabs draws the selected destination at the actual laid-out width.
	tabBar.selectionIndicatorImage = nil;
	if ([tabBar respondsToSelector:@selector(setBarTintColor:)]) {
		tabBar.barStyle = style;
		tabBar.translucent = NO;
		tabBar.barTintColor = self.expressive ? self.cellBackgroundColor : self.barBackgroundColor;
		tabBar.tintColor = self.barButtonColor;
	} else {
		tabBar.tintColor = self.expressive ? MARGB(21, 51, 45) : (self.dark ? MAWhite(0.16) : nil);
		tabBar.selectedImageTintColor = self.expressive ? self.onPrimaryContainerColor : self.accentColor;
	}

	for (UIViewController *controller in tabBarController.viewControllers) {
		if ([controller isKindOfClass:[UINavigationController class]]) {
			UINavigationBar *bar = ((UINavigationController *)controller).navigationBar;
			if ([bar respondsToSelector:@selector(setBarTintColor:)]) {
				bar.barStyle = style;
				bar.translucent = NO;
				bar.barTintColor = self.barBackgroundColor;
				bar.tintColor = self.barButtonColor;
				bar.titleTextAttributes = self.expressive
					? @{NSForegroundColorAttributeName: self.primaryTextColor, NSFontAttributeName: [UIFont boldSystemFontOfSize:18]}
					: @{NSForegroundColorAttributeName: self.primaryTextColor};
			} else {
				bar.tintColor = self.navigationBarTintColor;
			}
		}
	}
	if ([tabBarController respondsToSelector:@selector(setNeedsStatusBarAppearanceUpdate)]) {
		[tabBarController setNeedsStatusBarAppearanceUpdate];
	}
}

@end
