#import "MAInstructionsViewController.h"
#import "MALocalization.h"
#import "MAInstructionsStore.h"
#import "MATheme.h"
#import "MAWindowLayout.h"

@interface MAInstructionsViewController () <UITextViewDelegate>
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, assign) CGRect keyboardScreenFrame;
@end

@implementation MAInstructionsViewController

- (instancetype)init {
	self = [super init];
	if (self) {
		self.title = MALocalizedString(@"Инструкция");
		// Экран целиком под текст: таб-бар внизу только мешал бы клавиатуре.
		self.hidesBottomBarWhenPushed = YES;
	}
	return self;
}

- (void)dealloc {
	[[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	MATheme *theme = [MATheme sharedTheme];
	self.view.backgroundColor = theme.backgroundColor;

	self.textView = [[UITextView alloc] init];
	self.textView.font = [UIFont systemFontOfSize:16];
	self.textView.backgroundColor = theme.backgroundColor;
	self.textView.textColor = theme.primaryTextColor;
	self.textView.keyboardAppearance = theme.keyboardAppearance;
	self.textView.delegate = self;
	self.textView.autocorrectionType = UITextAutocorrectionTypeDefault;
	self.textView.alwaysBounceVertical = YES;
	self.textView.text = [MAInstructionsStore sharedStore].instructions;
	[self.view addSubview:self.textView];

	self.navigationItem.rightBarButtonItem =
		[[UIBarButtonItem alloc] initWithTitle:MALocalizedString(@"Очистить")
		                                  style:UIBarButtonItemStylePlain
		                                 target:self
		                                 action:@selector(clearTapped)];
	[self refreshState];

	[[NSNotificationCenter defaultCenter] addObserver:self
	                                          selector:@selector(keyboardWillChange:)
	                                              name:UIKeyboardWillChangeFrameNotification
	                                            object:nil];
	[[NSNotificationCenter defaultCenter] addObserver:self
	                                          selector:@selector(keyboardWillChange:)
	                                              name:UIKeyboardWillHideNotification
	                                            object:nil];
}

- (void)viewDidAppear:(BOOL)animated {
	[super viewDidAppear:animated];
	// Пустая инструкция — сразу открываем клавиатуру, чтобы можно было печатать.
	if ([MAInstructionsStore sharedStore].instructions.length == 0) {
		[self.textView becomeFirstResponder];
	}
}

- (void)viewWillDisappear:(BOOL)animated {
	[super viewWillDisappear:animated];
	[self.textView resignFirstResponder];
	self.keyboardScreenFrame = CGRectZero;
	[MAInstructionsStore sharedStore].instructions = self.textView.text;
	[[MAInstructionsStore sharedStore] synchronize];
}

- (void)viewDidLayoutSubviews {
	[super viewDidLayoutSubviews];
	CGRect bounds = MAUsableBounds(self.view);
	CGFloat height = MAVisibleHeight(self.view, bounds, self.keyboardScreenFrame, 44);
	CGFloat width = MIN(720, MAContentWidth(bounds.size.width));
	CGFloat x = floor(CGRectGetMidX(bounds) - width / 2);
	self.textView.frame = CGRectMake(x, bounds.origin.y, width, height);
}

#pragma mark - Состояние

- (void)refreshState {
	self.navigationItem.rightBarButtonItem.enabled = (self.textView.text.length > 0);
	if ([MATheme sharedTheme].expressive) [self.navigationController.view setNeedsLayout];
}

- (void)clearTapped {
	self.textView.text = @"";
	[MAInstructionsStore sharedStore].instructions = @"";
	[self refreshState];
	[self.textView becomeFirstResponder];
}

#pragma mark - UITextViewDelegate

- (void)textViewDidChange:(UITextView *)textView {
	[MAInstructionsStore sharedStore].instructions = textView.text;
	[self refreshState];
}

#pragma mark - Клавиатура

- (void)keyboardWillChange:(NSNotification *)notification {
	BOOL hiding = [notification.name isEqualToString:UIKeyboardWillHideNotification];
	if (!hiding && !self.textView.isFirstResponder) return;
	self.keyboardScreenFrame = hiding ? CGRectZero : [notification.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];

	NSTimeInterval duration = [notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
	[UIView animateWithDuration:duration animations:^{
		[self.view setNeedsLayout];
		[self.view layoutIfNeeded];
	}];
}

@end
