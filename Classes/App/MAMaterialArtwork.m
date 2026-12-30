#import "MAMaterialArtwork.h"
#import "MATheme.h"

@implementation MAMaterialArtwork

+ (UIImage *)button:(MAMaterialButton)button {
	MATheme *theme = [MATheme sharedTheme];
	// На каждом редактировании текста контроллер обновляет кнопки.
	static UIImage *icons[2][4];
	NSUInteger mode = theme.dark ? 1 : 0;
	if (icons[mode][button]) return icons[mode][button];
	UIColor *fill = theme.accentColor, *ink = theme.onAccentColor;
	CGFloat radius = 20;
	if (button == MAMaterialAdd) {
		fill = theme.tertiaryContainerColor;
		ink = theme.onTertiaryContainerColor;
		radius = 14;
	} else if (button == MAMaterialMic) {
		fill = theme.primaryContainerColor;
		ink = theme.onPrimaryContainerColor;
	} else if (button == MAMaterialStop) {
		fill = [UIColor colorWithRed:0.73 green:0.10 blue:0.14 alpha:1];
		ink = [UIColor whiteColor];
		radius = 12;
	}
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(40, 40), NO, 0);
	[fill setFill];
	[[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 40, 40) cornerRadius:radius] fill];
	[ink setStroke];
	[ink setFill];
	UIBezierPath *path = [UIBezierPath bezierPath];
	path.lineCapStyle = kCGLineCapRound;
	path.lineJoinStyle = kCGLineJoinRound;
	path.lineWidth = 2.4;
	switch (button) {
		case MAMaterialAdd:
			[path moveToPoint:CGPointMake(12, 20)];
			[path addLineToPoint:CGPointMake(28, 20)];
			[path moveToPoint:CGPointMake(20, 12)];
			[path addLineToPoint:CGPointMake(20, 28)];
			break;
		case MAMaterialSend:
			[path moveToPoint:CGPointMake(20, 28)];
			[path addLineToPoint:CGPointMake(20, 12)];
			[path moveToPoint:CGPointMake(13, 19)];
			[path addLineToPoint:CGPointMake(20, 12)];
			[path addLineToPoint:CGPointMake(27, 19)];
			break;
		case MAMaterialMic:
			[[UIBezierPath bezierPathWithRoundedRect:CGRectMake(16.5, 9.5, 7, 13) cornerRadius:3.5] fill];
			path.lineWidth = 2;
			[path addArcWithCenter:CGPointMake(20, 19) radius:7 startAngle:0 endAngle:M_PI clockwise:YES];
			[path moveToPoint:CGPointMake(20, 26)];
			[path addLineToPoint:CGPointMake(20, 30)];
			break;
		case MAMaterialStop:
			[[UIBezierPath bezierPathWithRoundedRect:CGRectMake(13, 13, 14, 14) cornerRadius:3] fill];
			break;
	}
	[path stroke];
	UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	icons[mode][button] = image;
	return image;
}

// Розетка с четырёхлучевой звездой для приветствия.
+ (UIImage *)rosette {
	MATheme *theme = [MATheme sharedTheme];
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(80, 80), NO, 0);
	CGContextRef context = UIGraphicsGetCurrentContext();
	CGContextTranslateCTM(context, 40, 40);
	UIBezierPath *flower = [UIBezierPath bezierPath];
	for (NSInteger i = 0; i < 240; i++) {
		CGFloat a = 2 * M_PI * i / 240;
		CGFloat r = 36 + 2.4 * cos(12 * a);
		CGPoint point = CGPointMake(r * cos(a), r * sin(a));
		if (i == 0) [flower moveToPoint:point];
		else [flower addLineToPoint:point];
	}
	[flower closePath];
	[theme.primaryContainerColor setFill];
	[flower fill];
	[theme.accentColor setFill];
	UIBezierPath *spark = [UIBezierPath bezierPath];
	[spark moveToPoint:CGPointMake(0, -22)];
	[spark addQuadCurveToPoint:CGPointMake(22, 0) controlPoint:CGPointMake(3, -3)];
	[spark addQuadCurveToPoint:CGPointMake(0, 22) controlPoint:CGPointMake(3, 3)];
	[spark addQuadCurveToPoint:CGPointMake(-22, 0) controlPoint:CGPointMake(-3, 3)];
	[spark addQuadCurveToPoint:CGPointMake(0, -22) controlPoint:CGPointMake(-3, -3)];
	[spark fill];
	UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	return image;
}

// Растягивается только середина, внешний угол у последней строки собран плотнее.
+ (UIImage *)bubbleForUser:(BOOL)user {
	MATheme *theme = [MATheme sharedTheme];
	static UIImage *bubbles[2][2];
	NSUInteger mode = theme.dark ? 1 : 0;
	if (bubbles[mode][user ? 1 : 0]) return bubbles[mode][user ? 1 : 0];
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(41, 41), NO, 0);
	CGRect box = CGRectMake(0, 0, 41, 41);
	UIRectCorner corners = UIRectCornerTopLeft | UIRectCornerTopRight |
		(user ? UIRectCornerBottomLeft : UIRectCornerBottomRight);
	[[UIBezierPath bezierPathWithRoundedRect:box cornerRadius:6] addClip];
	[(user ? theme.primaryContainerColor : theme.cellBackgroundColor) setFill];
	[[UIBezierPath bezierPathWithRoundedRect:box byRoundingCorners:corners cornerRadii:CGSizeMake(20, 20)] fill];
	UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	UIImage *bubble = [image resizableImageWithCapInsets:UIEdgeInsetsMake(20, 20, 20, 20) resizingMode:UIImageResizingModeStretch];
	bubbles[mode][user ? 1 : 0] = bubble;
	return bubble;
}
@end
