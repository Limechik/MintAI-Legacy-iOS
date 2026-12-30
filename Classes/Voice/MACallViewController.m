#import "MACallViewController.h"
#import "MATheme.h"
#import "MAWindowLayout.h"
#import "MAMintWaveView.h"
#import "MACallOptions.h"
#import "MACallGate.h"
#import "MASttEngine.h"
#import "MAVoiceService.h"
#import "MAVoiceSettingsViewController.h"
#import "MAProviderRegistry.h"
#import "MAHTTPClient.h"
#import "MAInstructionsStore.h"
#import "MAMessage.h"
#import "MALocalization.h"
#import <QuartzCore/QuartzCore.h>
#import <AVFoundation/AVFoundation.h>

@implementation MACallNavigationController

- (UIViewController *)childViewControllerForStatusBarStyle {
	return nil;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
	// У звонка всегда тёмный фон, а настройки используют тему приложения.
	BOOL inCall = [self.topViewController isKindOfClass:[MACallViewController class]];
	return [MATheme statusBarStyleForDarkBackground:inCall || [MATheme sharedTheme].dark];
}

@end

typedef NS_ENUM(NSInteger, MACallPhase) {
	MAReady, MAListening, MATranscribing, MAThinking, MASpeaking, MAPaused, MAEnded
};

static UIColor *MAMint(void) {
	return [UIColor colorWithRed:0.45 green:1 blue:0.81 alpha:1];
}

static UILabel *MACallLabel(UIView *view, CGFloat size, BOOL bold, UIColor *color) {
	UILabel *label = [[UILabel alloc] init];
	label.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
	label.textColor = color;
	label.backgroundColor = [UIColor clearColor];
	label.textAlignment = NSTextAlignmentCenter;
	label.adjustsFontSizeToFitWidth = YES;
	label.minimumScaleFactor = 0.72;
	[view addSubview:label];
	return label;
}

typedef NS_ENUM(NSInteger, MACallIcon) { MAIconMic, MAIconPause, MAIconEnd, MAIconSettings };

static UIImage *MACallIconImage(MACallIcon icon) {
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(32,32), NO, 0);
	CGContextRef c = UIGraphicsGetCurrentContext();
	UIColor *ink = (icon == MAIconMic || icon == MAIconPause)
		? [UIColor colorWithRed:0.025 green:0.18 blue:0.15 alpha:1] : [UIColor whiteColor];
	[ink setStroke];
	[ink setFill];
	CGContextSetLineWidth(c, 2.2);
	CGContextSetLineCap(c, kCGLineCapRound);
	if (icon == MAIconMic) {
		[[UIBezierPath bezierPathWithRoundedRect:CGRectMake(12,4,8,15) cornerRadius:4] fill];
		CGContextAddArc(c,16,15,8.5,0,M_PI,0);
		CGContextMoveToPoint(c,16,24); CGContextAddLineToPoint(c,16,28);
		CGContextMoveToPoint(c,12,28); CGContextAddLineToPoint(c,20,28);
		CGContextStrokePath(c);
	} else if (icon == MAIconPause) {
		for (int i=0; i<2; ++i)
			[[UIBezierPath bezierPathWithRoundedRect:CGRectMake(9+i*10,7,4,18) cornerRadius:2] fill];
	} else if (icon == MAIconEnd) {
		CGContextMoveToPoint(c,1,18);
		CGContextAddCurveToPoint(c,2,6,30,6,31,18);
		CGContextAddQuadCurveToPoint(c,31,21,29,21);
		CGContextAddLineToPoint(c,23,20);
		CGContextAddLineToPoint(c,22,15);
		CGContextAddQuadCurveToPoint(c,16,13,10,15);
		CGContextAddLineToPoint(c,9,20);
		CGContextAddLineToPoint(c,3,21);
		CGContextAddQuadCurveToPoint(c,1,21,1,18);
		CGContextFillPath(c);
	} else {
		for (int i=0; i<3; ++i) {
			CGFloat y = 8+i*8, x = i == 1 ? 21 : 11;
			CGContextMoveToPoint(c,5,y); CGContextAddLineToPoint(c,27,y);
			CGContextStrokePath(c);
			CGContextFillEllipseInRect(c,CGRectMake(x-3,y-3,6,6));
		}
	}
	UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	return image;
}

@interface MACallViewController ()
@property (nonatomic) MACallPhase phase;
@property (nonatomic) NSUInteger generation;
@property (nonatomic, strong) NSMutableArray *history;
@property (nonatomic, copy) void (^onExchange)(MAMessage *, MAMessage *);
@property (nonatomic, strong) id<MACancellableRequest> chatRequest;
@property (nonatomic, strong) UILabel *brand, *provider, *route, *state, *hint, *caption;
@property (nonatomic, strong) UIButton *toggle, *endButton, *settings;
@property (nonatomic, strong) MAMintWaveView *wave;
@property (nonatomic, strong) CAGradientLayer *background;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic) CFTimeInterval resumeAt;
@property (nonatomic) BOOL previousIdleSetting;
@end

@implementation MACallViewController {
	MACallGate _gate;
}

- (instancetype)initWithHistory:(NSArray *)history onExchange:(void (^)(MAMessage *, MAMessage *))onExchange {
	self = [super init];
	if (self) {
		_history = [history mutableCopy];
		_onExchange = [onExchange copy];
		self.title = MALocalizedString(@"Звонок");
	}
	return self;
}

- (UIButton *)button:(MACallIcon)icon color:(UIColor *)color action:(SEL)action name:(NSString *)name {
	UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
	b.backgroundColor = color;
	[b setImage:MACallIconImage(icon) forState:UIControlStateNormal];
	[b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
	b.accessibilityLabel = name;
	[self.view addSubview:b];
	return b;
}

- (void)viewDidLoad {
	[super viewDidLoad];
	self.background = [CAGradientLayer layer];
	UIColor *night = [UIColor colorWithRed:0.025 green:0.075 blue:0.095 alpha:1];
	UIColor *deep = [UIColor colorWithRed:0.025 green:0.19 blue:0.17 alpha:1];
	self.background.colors = @[(id)night.CGColor, (id)deep.CGColor, (id)night.CGColor];
	[self.view.layer addSublayer:self.background];
	self.wave = [[MAMintWaveView alloc] initWithFrame:CGRectZero];
	[self.wave addTarget:self action:@selector(waveTapped) forControlEvents:UIControlEventTouchUpInside];
	[self.view addSubview:self.wave];
	UIColor *fog = [UIColor colorWithRed:0.68 green:0.81 blue:0.80 alpha:1];
	self.brand = MACallLabel(self.view,12,YES,MAMint());
	self.provider = MACallLabel(self.view,24,YES,[UIColor whiteColor]);
	self.route = MACallLabel(self.view,13,NO,fog);
	self.state = MACallLabel(self.view,21,YES,MAMint());
	self.hint = MACallLabel(self.view,13,NO,fog);
	self.caption = MACallLabel(self.view,16,NO,[UIColor whiteColor]);
	self.caption.numberOfLines = 3;
	self.caption.adjustsFontSizeToFitWidth = NO;
	self.caption.lineBreakMode = NSLineBreakByTruncatingTail;
	self.toggle = [self button:MAIconMic color:MAMint() action:@selector(toggleListening) name:nil];
	self.endButton = [self button:MAIconEnd color:[UIColor colorWithRed:0.96 green:0.27 blue:0.33 alpha:1]
		action:@selector(endCall) name:MALocalizedString(@"Завершить звонок")];
	self.settings = [self button:MAIconSettings color:[UIColor colorWithWhite:1 alpha:0.13]
		action:@selector(showSettings) name:MALocalizedString(@"Настройки")];
	NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
	[center addObserver:self selector:@selector(interrupted:) name:UIApplicationWillResignActiveNotification object:nil];
	[center addObserver:self selector:@selector(interrupted:) name:AVAudioSessionInterruptionNotification object:nil];
}

- (void)viewDidLayoutSubviews {
	[super viewDidLayoutSubviews];
	CGRect bounds = MAUsableBounds(self.view);
	CGFloat w = MIN(920, bounds.size.width), h = MIN(912, bounds.size.height);
	CGFloat x = floor(CGRectGetMidX(bounds) - w / 2);
	CGFloat y = floor(CGRectGetMidY(bounds) - h / 2);
	BOOL wide = w >= 600 && h >= 550;
	BOOL compact = h < 385;
	self.background.frame = self.view.bounds;
	self.brand.frame = CGRectMake(x+16,y+(compact ? 3 : 20),w-32,18);
	self.provider.frame = CGRectMake(x+16,y+(compact ? 22 : 44),w-32,30);
	self.route.frame = CGRectMake(x+10,y+(compact ? 50 : 77),w-20,20);
	CGFloat controls = y + h - (compact ? 40 : wide ? 76 : 61);
	CGFloat stateY = controls - (compact ? 108 : wide ? 180 : 160);
	CGFloat waveY = y + (compact ? 71 : 101);
	CGFloat waveHeight = MAX(0, MIN(wide ? 440 : 320, stateY-waveY));
	self.wave.frame = CGRectMake(x, floor((waveY+stateY-waveHeight)/2), w, waveHeight);
	self.state.frame = CGRectMake(x+15,stateY,w-30,27);
	self.hint.frame = CGRectMake(x+10,stateY+28,w-20,19);
	self.caption.numberOfLines = compact ? 1 : 3;
	CGFloat captionWidth = MIN(640, w-44);
	self.caption.frame = CGRectMake(x+(w-captionWidth)/2,stateY+49,captionWidth,compact ? 21 : 65);
	NSArray *buttons = @[self.toggle,self.endButton,self.settings];
	for (NSInteger i=0; i<3; i++) {
		UIButton *b = buttons[i];
		CGFloat size = (i == 1 ? 66 : 54) + (wide ? 12 : compact ? -8 : 0);
		b.bounds = CGRectMake(0,0,size,size);
		b.center = CGPointMake(x+w/2 + (i-1)*MIN(w*0.28,wide ? 136 : 106),controls);
		b.layer.cornerRadius = size/2;
	}
}

- (void)viewWillAppear:(BOOL)animated {
	[super viewWillAppear:animated];
	[self.navigationController setNavigationBarHidden:YES animated:animated];
	[[MAVoiceService sharedService] stopSpeaking];
	self.previousIdleSetting = [UIApplication sharedApplication].idleTimerDisabled;
	__weak typeof(self) weakSelf = self;
	[MAVoiceService sharedService].errorHandler = ^(NSString *message) {
		[weakSelf pauseWithMessage:message];
	};
	[self refreshRoute];
	if (self.phase == MAReady) self.caption.text = MALocalizedString(@"После паузы фраза отправится в чат");
	[self setStage:self.phase == MAReady ? MAReady : MAPaused];
}

- (void)viewDidAppear:(BOOL)animated {
	[super viewDidAppear:animated];
	self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(frame:)];
	self.displayLink.frameInterval = 2;
	[self.displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)viewWillDisappear:(BOOL)animated {
	[super viewWillDisappear:animated];
	[self.displayLink invalidate];
	self.displayLink = nil;
	[self stopWork];
	[MAVoiceService sharedService].errorHandler = nil;
}

- (void)dealloc {
	[[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)refreshRoute {
	id<MAProvider> ai = [MAProviderRegistry sharedRegistry].activeProvider;
	MAVoiceService *v = [MAVoiceService sharedService];
	self.brand.text = [@"MINTAI   /   " stringByAppendingString:[MALocalizedString(@"Звонок") uppercaseString]];
	self.provider.text = ai.displayName;
	NSString *source = v.sttMode == MAVoiceSTTModeOnDevice ? @"Whisper" : v.sttProvider.model;
	self.route.text = [NSString stringWithFormat:@"%@  →  %@  →  %@",source,ai.model ?: @"…",[MACallOptions shared].voiceName];
}

- (void)setStage:(MACallPhase)phase {
	self.phase = phase;
	BOOL paused = phase == MAReady || phase == MAPaused || phase == MAEnded;
	[UIApplication sharedApplication].idleTimerDisabled = paused ? self.previousIdleSetting : YES;
	[self.toggle setImage:MACallIconImage(paused ? MAIconMic : MAIconPause) forState:UIControlStateNormal];
	self.toggle.accessibilityLabel = MALocalizedString(paused ? @"Начать разговор" : @"Пауза");
	NSString *state = nil, *hint = nil;
	switch (phase) {
		case MAReady:
		case MAPaused:
			state = phase == MAReady ? @"Начать разговор" : @"На паузе";
			hint = @"Нажмите микрофон или волну";
			break;
		case MAListening:
			state = @"Слушаю";
			hint = @"После паузы фраза отправится в чат";
			break;
		case MATranscribing: state = @"Распознаю…"; break;
		case MAThinking: state = @"Готовлю ответ…"; break;
		case MASpeaking: state = @"Озвучиваю…"; break;
		case MAEnded: return;
	}
	self.state.text = MALocalizedString(state);
	self.hint.text = MALocalizedString(hint ?: @"Коснитесь волны, чтобы перебить");
	self.wave.accessibilityLabel = self.hint.text;
}

- (void)stopWork {
	self.generation++;
	self.resumeAt = 0;
	[self.chatRequest cancel];
	self.chatRequest = nil;
	MAVoiceService *v = [MAVoiceService sharedService];
	[v cancelRecording];
	[v cancelTranscription];
	[v stopSpeaking];
	[[AVAudioSession sharedInstance] setActive:NO error:NULL];
	[UIApplication sharedApplication].idleTimerDisabled = self.previousIdleSetting;
}

- (void)pauseWithMessage:(NSString *)message {
	if (self.phase == MAEnded) return;
	[self stopWork];
	[self setStage:MAPaused];
	if (message.length) self.caption.text = message;
}

- (void)interrupted:(NSNotification *)notification {
	if (!self.displayLink || self.phase == MAReady || self.phase == MAPaused || self.phase == MAEnded) return;
	[self pauseWithMessage:nil];
}

- (void)showSettings {
	[self pauseWithMessage:nil];
	[self.navigationController setNavigationBarHidden:NO animated:YES];
	[self.navigationController pushViewController:[[MAVoiceSettingsViewController alloc] init] animated:YES];
}

- (void)endCall {
	[self setStage:MAEnded];
	[self stopWork];
	[self dismissViewControllerAnimated:YES completion:nil];
}

- (void)toggleListening {
	if (self.phase == MAPaused || self.phase == MAReady) {
		id<MAProvider> ai = [MAProviderRegistry sharedRegistry].activeProvider;
		NSString *error = [[MACallOptions shared] configurationError];
		if (!ai.model.length || !ai.baseURLString.length || (ai.requiresAPIKey && !ai.apiKey.length))
			error = MALocalizedString(@"В настройках звонка выберите модель чата и укажите ключ провайдера.");
		if (error) {
			[self pauseWithMessage:error];
			return;
		}
		self.caption.text = @"";
		[self listen];
	} else {
		[self pauseWithMessage:nil];
	}
}

- (void)waveTapped {
	if (self.phase == MAEnded) return;
	if (self.phase == MAReady || self.phase == MAPaused) {
		[self toggleListening];
	} else if (self.phase == MAListening) {
		if (_gate.active && [MAVoiceService sharedService].recordingDuration >= 0.6) [self recognize];
	} else {
		[self stopWork];
		[self listen];
	}
}

- (void)listen {
	if (self.phase == MAEnded) return;
	self.generation++;
	self.resumeAt = 0;
	_gate = (MACallGate){0};
	[self setStage:MAListening];
	__weak typeof(self) weakSelf = self;
	[[MAVoiceService sharedService] startRecordingWithCompletion:^(NSError *error) {
		if (error) [weakSelf pauseWithMessage:error.localizedDescription];
	}];
}

- (void)frame:(CADisplayLink *)link {
	MAVoiceService *v = [MAVoiceService sharedService];
	float level = 0;
	BOOL working = self.phase == MATranscribing || self.phase == MAThinking;
	if (self.phase == MAListening) {
		if (!v.recording) {
			[self pauseWithMessage:MALocalizedString(@"Запись прервана")];
			return;
		}
		level = v.recordingLevel;
		MACallOptions *o = [MACallOptions shared];
		BOOL active = _gate.active;
		MAGateAction action = MACallGateStep(&_gate,v.recordingDuration,level,o.threshold,o.pauseDuration,MASttEngineMaxSeconds());
		if (!active && _gate.active) {
			self.hint.text = MALocalizedString(@"Коснитесь волны, чтобы отправить");
			self.wave.accessibilityLabel = self.hint.text;
		}
		if (_gate.active) {
			int elapsed = (int)(v.recordingDuration - _gate.start);
			NSString *title = [NSString stringWithFormat:@"%@  ·  0:%02d / 0:%02d",
				MALocalizedString(@"Слышу вас"), elapsed, MASttEngineMaxSeconds()];
			if (![self.state.text isEqualToString:title]) self.state.text = title;
		}
		if (action == MARestart) {
			[v cancelRecording];
			[self listen];
		} else if (action == MARecognize) {
			[self recognize];
		}
	} else if (self.phase == MASpeaking) {
		if (v.playingAudio) {
			level = v.playbackLevel;
			self.state.text = MALocalizedString(@"Говорю");
		} else if (v.speaking) {
			working = YES;
		} else if (!self.resumeAt) {
			self.resumeAt = link.timestamp + 0.32;
		} else if (link.timestamp >= self.resumeAt) {
			[self listen];
		}
	}
	[self.wave animateLevel:level working:working paused:self.phase == MAPaused || self.phase == MAReady];
}

- (void)recognize {
	if (self.phase != MAListening) return;
	[self setStage:MATranscribing];
	NSUInteger generation = self.generation;
	__weak typeof(self) weakSelf = self;
	[[MAVoiceService sharedService] finishRecordingAndTranscribe:^(NSString *text, NSError *error) {
		__strong typeof(weakSelf) owner = weakSelf;
		if (!owner || generation != owner.generation) return;
		if (error || !text.length) {
			[owner pauseWithMessage:error.localizedDescription ?: MALocalizedString(@"Речь не распознана — попробуй ещё раз")];
			return;
		}
		[owner ask:text];
	}];
}

- (void)ask:(NSString *)text {
	[self setStage:MAThinking];
	self.caption.text = text;
	MAMessage *question = [MAMessage messageWithRole:MAMessageRoleUser content:text];
	NSString *prompt = [[MAInstructionsStore sharedStore] activeInstructions] ?: @"";
	NSString *voicePrompt = @"Answer conversationally in the user's language. Prefer one to three short sentences, in plain text suitable for speaking aloud.";
	NSString *system = prompt.length ? [NSString stringWithFormat:@"%@\n%@", prompt, voicePrompt] : voicePrompt;
	NSMutableArray *messages = [NSMutableArray arrayWithObject:[MAMessage messageWithRole:MAMessageRoleSystem content:system]];
	[messages addObjectsFromArray:self.history];
	[messages addObject:question];
	id<MAProvider> ai = [MAProviderRegistry sharedRegistry].activeProvider;
	NSUInteger generation = self.generation;
	__weak typeof(self) weakSelf = self;
	self.chatRequest = [ai sendCallMessages:messages completion:^(NSString *reply, NSError *error) {
		__strong typeof(weakSelf) owner = weakSelf;
		if (!owner || generation != owner.generation) return;
		owner.chatRequest = nil;
		if (error || !reply.length) {
			[owner pauseWithMessage:error.localizedDescription ?: MALocalizedString(@"Модель не вернула текст")];
			return;
		}
		MAMessage *answer = [MAMessage messageWithRole:MAMessageRoleAssistant content:reply];
		[owner.history addObject:question];
		[owner.history addObject:answer];
		if (owner.onExchange) owner.onExchange(question,answer);
		owner.caption.text = reply;
		[owner setStage:MASpeaking];
		[[MAVoiceService sharedService] speakCallText:reply];
	}];
}

@end
