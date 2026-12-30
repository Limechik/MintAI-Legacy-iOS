#import "MAMaterialMotion.h"
#import "MATheme.h"
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>

@implementation MAMaterialMotion

+ (BOOL)enabled {
	if (![MATheme sharedTheme].expressive) return NO;
	// Функции нет на iOS 6. Проверяем текущее значение при каждом действии.
	static BOOL (*reduceMotion)(void);
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		reduceMotion = dlsym(RTLD_DEFAULT, "UIAccessibilityIsReduceMotionEnabled");
	});
	return !reduceMotion || !reduceMotion();
}

+ (CAMediaTimingFunction *)easing {
	return [CAMediaTimingFunction functionWithControlPoints:0.18 :0.82 :0.22 :1.0];
}

+ (void)fade:(UIView *)view {
	if (!view.window || !self.enabled) return;
	CATransition *fade = [CATransition animation];
	fade.type = kCATransitionFade;
	fade.duration = .25;
	fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
	[view.layer addAnimation:fade forKey:@"ma.fade"];
}

// Двигаем только отображение слоя. Позиции UIKit остаются верны при повороте,
// прокрутке, повторном нажатии и смене клавиатуры.
+ (void)reveal:(UIView *)view offset:(CGFloat)offset {
	if (!self.enabled) return;
	CABasicAnimation *rise = [CABasicAnimation animationWithKeyPath:@"position.y"];
	rise.additive = YES;
	rise.fromValue = @(offset);
	rise.toValue = @0;
	rise.duration = .34;
	rise.timingFunction = self.easing;
	CABasicAnimation *appear = [CABasicAnimation animationWithKeyPath:@"opacity"];
	appear.fromValue = @0;
	appear.toValue = @(view.layer.opacity);
	appear.duration = .18;
	CAAnimationGroup *group = [CAAnimationGroup animation];
	group.animations = @[rise, appear];
	group.duration = rise.duration;
	[view.layer addAnimation:group forKey:@"ma.reveal"];
}

+ (void)slide:(UIView *)view fromOffset:(CGFloat)offset {
	if (!view.window || !self.enabled) return;
	CABasicAnimation *slide = [CABasicAnimation animationWithKeyPath:@"position.x"];
	slide.additive = YES;
	slide.fromValue = @(offset);
	slide.toValue = @0;
	slide.duration = .28;
	slide.timingFunction = self.easing;
	[view.layer addAnimation:slide forKey:@"ma.slide"];
}

+ (void)pop:(UIView *)view {
	if (!view.window || !self.enabled) return;
	CAKeyframeAnimation *pop = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
	pop.values = @[@0.72, @1.055, @0.993, @1.0];
	pop.keyTimes = @[@0, @0.52, @0.8, @1];
	pop.calculationMode = kCAAnimationCubic;
	pop.duration = .34;
	[view.layer addAnimation:pop forKey:@"ma.scale"];
}

+ (void)press:(UIView *)view {
	if (!view.window || !self.enabled) return;
	CAKeyframeAnimation *press = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
	press.values = @[@1, @.975, @1.003, @1];
	press.keyTimes = @[@0, @.31, @.83, @1];
	press.calculationMode = kCAAnimationCubic;
	press.duration = .29;
	[view.layer addAnimation:press forKey:@"ma.scale"];
}
@end
