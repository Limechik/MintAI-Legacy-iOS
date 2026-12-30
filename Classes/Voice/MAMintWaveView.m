#import "MAMintWaveView.h"
#import "MAWaveShape.h"
#import <QuartzCore/QuartzCore.h>

@implementation MAMintWaveView {
	float _phase, _amplitude;
	CFTimeInterval _lastFrame;
}

- (instancetype)initWithFrame:(CGRect)frame {
	self = [super initWithFrame:frame];
	if (self) {
		self.opaque = NO;
		self.backgroundColor = [UIColor clearColor];
		self.contentMode = UIViewContentModeRedraw;
		self.isAccessibilityElement = YES;
		self.accessibilityTraits = UIAccessibilityTraitButton;
	}
	return self;
}

- (void)animateLevel:(float)level working:(BOOL)working paused:(BOOL)paused {
	CFTimeInterval now = CACurrentMediaTime();
	float dt = MIN(0.06, now - _lastFrame);
	_lastFrame = now;
	_phase += dt * (paused ? 0.7f : working ? 3.8f : 1.9f + 3.8f*level);
	if (_phase > 8*M_PI) _phase -= 8*M_PI;
	float target = paused ? 0.22f : working ? 0.42f + 0.12f*sinf(_phase) : 0.17f + 0.83f*sqrtf(level);
	_amplitude += (target - _amplitude) * MIN(1.f, dt * (target > _amplitude ? 14.f : 5.f));
	[self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
	CGContextRef ctx = UIGraphicsGetCurrentContext();
	CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
	CGFloat amplitude = h * 0.45f * _amplitude;
	CGContextSetLineCap(ctx, kCGLineCapRound);
	CGContextSetLineJoin(ctx, kCGLineJoinRound);
	CGContextSetBlendMode(ctx, kCGBlendModePlusLighter);
	for (int line = 0; line < 16; ++line) {
		float t = line / 15.f;
		BOOL edge = line == 0 || line == 15;
		CGContextSetRGBStrokeColor(ctx, 0.18f + t*0.36f, 1, 0.92f - t*0.27f,
			edge ? 0.87f : (line == 7 ? 0.54f : 0.18f));
		CGContextSetLineWidth(ctx, edge ? 1.7 : 0.85);
		CGPoint points[81];
		for (int i = 0; i <= 80; ++i) {
			float u = i/80.f;
			points[i] = CGPointMake(u*w, h/2 + amplitude*MAWaveShape(u,t,_phase));
		}
		CGContextAddLines(ctx, points, 81);
		CGContextStrokePath(ctx);
	}
}
@end
