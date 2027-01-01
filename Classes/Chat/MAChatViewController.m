#import "MAChatViewController.h"
#import "MAMaterialDialog.h"
#import "MAWindowLayout.h"
#import "MALocalization.h"
#import "MATheme.h"
#import "MAMaterialArtwork.h"
#import "MAMaterialMotion.h"
#import "MAChatMessageCell.h"
#import "MAChatImageCell.h"
#import "MAChatItem.h"
#import "MAProviderRegistry.h"
#import "MAProvidersSettingsViewController.h"
#import "MAImageProviderRegistry.h"
#import "MAProvider.h"
#import "MAChatStream.h"
#import "MAImageProvider.h"
#import "MAMessage.h"
#import "MAChatSession.h"
#import "MAChatHistoryStore.h"
#import "MAPrivacySettings.h"
#import "MAWallpaperStore.h"
#import "MAVoiceService.h"
#import "MACallOptions.h"
#import "MACallViewController.h"
#import "MASttEngine.h"
#import "MAInstructionsStore.h"
#import <QuartzCore/QuartzCore.h>

// Декларации для сборки armv7 на SDK 6.1. Реализация есть начиная с iOS 7.
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 70000
@interface UIViewController (MAIOS7Layout)
@property(nonatomic) NSUInteger edgesForExtendedLayout;
@property(nonatomic) BOOL automaticallyAdjustsScrollViewInsets;
@end
#endif

static NSString *const kMessageCellIdentifier = @"MessageCell";
static NSString *const kImageCellIdentifier = @"ImageCell";
static const CGFloat kAttachmentBarHeight = 60.0;

@interface MAChatViewController () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate,
                                     UIActionSheetDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate>

@property (nonatomic, strong) UIImageView *backgroundImageView;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *inputBar;
@property (nonatomic, strong) UIButton *plusButton;
@property (nonatomic, strong) UITextField *inputField;
@property (nonatomic, strong) UIButton *sendButton;

// Голосовой ввод дополняет черновик. Отправка только по явной команде.
@property (nonatomic, strong) UIButton *micButton;
@property (nonatomic, strong) UIButton *cancelVoiceButton;
@property (nonatomic, strong) UILabel *voiceLabel;
@property (nonatomic, strong) UIProgressView *voiceMeter;
@property (nonatomic, strong) NSTimer *recordTimer;
@property (nonatomic, assign) NSUInteger dictationGeneration;
@property (nonatomic, assign) NSRange dictationRange;
@property (nonatomic, assign) BOOL nextSendIsVoice;
@property (nonatomic, assign) BOOL isTranscribing;
@property (nonatomic, strong) NSMutableArray *items; // MAChatItem*
@property (nonatomic, assign) BOOL isSending;
@property (nonatomic, strong) id<MACancellableRequest> replyTask;
@property (nonatomic, strong) MAChatItem *partialReply;
@property (nonatomic, assign) NSUInteger replyGeneration;
@property (nonatomic, assign) CGRect keyboardScreenFrame;

// Плейсхолдер по центру ленты, пока в чате ещё нет ни одного сообщения —
// "Привет! Я <провайдер>\nНапиши сообщение.". Скрывается, как только
// появляется первый item, и обновляет текст при смене активного провайдера
// (см. -updateEmptyState).
@property (nonatomic, strong) UILabel *emptyStateLabel;
@property (nonatomic, strong) UIImageView *welcomeMark;

// Сессия истории, в которую пишется текущая переписка. nil, пока не
// отправлено первое сообщение — создаётся лениво в -persistCurrentSession.
@property (nonatomic, strong) MAChatSession *currentSession;
// YES, если эта переписка шла (хотя бы частично) в режиме инкогнито: она не
// пишется в историю до «Нового чата», даже если режим уже выключили.
@property (nonatomic, assign) BOOL incognitoConversation;
// YES, если экран экран открыт из MAChatHistoryViewController (тогда это не корень
// вкладки "Chat", у него уже есть системная кнопка "Назад", а "Новый чат"
// не нужен).
@property (nonatomic, assign) BOOL openedFromHistory;
@property (nonatomic, assign) BOOL hasScrolledToInitialBottom;

// Фото, выбранное через "+", но ещё не отправленное — показывается
// превью-плашкой над полем ввода, пока пользователь не нажмёт "Отправить"
// (или не уберёт его крестиком).
@property (nonatomic, strong) UIView *attachmentBar;
@property (nonatomic, strong) UIImageView *attachmentThumbnail;
@property (nonatomic, strong) UIButton *attachmentRemoveButton;
@property (nonatomic, strong) UIImage *pendingImage;

// Действия текущего меню "+", по одному блоку на кнопку — так порядок кнопок
// в UIActionSheet не приходится дублировать хардкодом индексов в делегате,
// список доступных опций всё равно зависит от возможностей устройства
// (симулятор и iPod touch без камеры не показывают пункт "Сделать фото").
@property (nonatomic, strong) NSArray *plusMenuActions;

@end

@implementation MAChatViewController {
	MAPhotoPresenter *_photoPresenter;
	__weak MAChatItem *_appearingItem;
	CFTimeInterval _revealDeadline;
}

- (instancetype)init {
	self = [super init];
	if (self) {
		_items = [NSMutableArray array];
	}
	return self;
}

- (instancetype)initWithSession:(MAChatSession *)session {
	self = [super init];
	if (self) {
		_currentSession = session;
		_openedFromHistory = YES;

		NSMutableArray *items = [NSMutableArray arrayWithCapacity:session.messages.count];
		for (MAMessage *message in session.messages) {
			[items addObject:[MAChatItem textItemWithMessage:message]];
		}
		_items = items;
	}
	return self;
}

- (void)dealloc {
	[_replyTask cancel];
	[[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)hasPendingConversation {
	return self.isSending || self.inputField.text.length || self.pendingImage;
}

#pragma mark - Lifecycle

- (void)viewDidLoad {
	[super viewDidLoad];
	// Рамки ленты и ввода задаём сами, внутри области между двумя барами.
	if ([self respondsToSelector:@selector(setEdgesForExtendedLayout:)]) {
		self.edgesForExtendedLayout = 0;
		self.automaticallyAdjustsScrollViewInsets = NO;
	}
	self.view.backgroundColor = [MATheme sharedTheme].backgroundColor;

	self.navigationItem.rightBarButtonItem =
		[[UIBarButtonItem alloc] initWithTitle:MALocalizedString(@"Провайдер")
		                                  style:UIBarButtonItemStylePlain
		                                 target:self
		                                 action:@selector(showProviderPicker)];

	if (!self.openedFromHistory) {
		// На вкладке-корне "Chat" — кнопка сброса на чистый лист (старая
		// переписка к этому моменту уже сохранена в историю, см.
		// -persistCurrentSession, так что ничего не теряется).
		UIBarButtonItem *newChatItem =
			[[UIBarButtonItem alloc] initWithTitle:@"+"
			                                  style:UIBarButtonItemStylePlain
			                                 target:self
			                                 action:@selector(newChatTapped)];
		// Вместо подписи «Новый чат» — просто «+»; для VoiceOver оставляем понятное название.
		newChatItem.accessibilityLabel = MALocalizedString(@"Новый чат");
		self.navigationItem.leftBarButtonItem = newChatItem;
	}

	[self setupBackgroundImageView];
	[self setupTableView];
	[self setupInputBar];
	[self setupAttachmentBar];
	[self updateTitleWithActiveProvider];
	if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
		[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(savedInAnotherPane:)
			name:MAChatSessionSavedNotification object:nil];
	}

	[[NSNotificationCenter defaultCenter] addObserver:self
	                                          selector:@selector(keyboardWillChangeFrame:)
	                                              name:UIKeyboardWillChangeFrameNotification
	                                            object:nil];
	[[NSNotificationCenter defaultCenter] addObserver:self
	                                          selector:@selector(keyboardWillHide:)
	                                              name:UIKeyboardWillHideNotification
	                                            object:nil];
	[[NSNotificationCenter defaultCenter] addObserver:self
	                                          selector:@selector(voiceStateDidChange:)
	                                              name:MAVoiceStateDidChangeNotification
	                                            object:nil];
	[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appInactive:)
		name:UIApplicationWillResignActiveNotification object:nil];
	[[NSNotificationCenter defaultCenter] addObserver:self
	                                          selector:@selector(wallpaperDidChange:)
	                                              name:MAWallpaperDidChangeNotification
	                                            object:nil];
	[[NSNotificationCenter defaultCenter] addObserver:self
	                                          selector:@selector(languageDidChange:)
	                                              name:MALanguageDidChangeNotification
	                                            object:nil];
	[[NSNotificationCenter defaultCenter] addObserver:self
	                                          selector:@selector(themeDidChange:)
	                                              name:MAThemeDidChangeNotification
	                                            object:nil];
	[[NSNotificationCenter defaultCenter] addObserver:self
	                                          selector:@selector(incognitoDidChange:)
	                                              name:MAIncognitoDidChangeNotification
	                                            object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
	[super viewWillAppear:animated];
	[self updateTitleWithActiveProvider];
	[self refreshBackgroundImage];

	// Пока экран на виду — ошибки озвучки показываем именно на нём.
	__weak typeof(self) weakSelf = self;
	[MAVoiceService sharedService].errorHandler = ^(NSString *message) {
		[weakSelf showAlertWithTitle:MALocalizedString(@"Голос") message:message];
	};
	[self updateActionButtons];
}

- (void)viewDidAppear:(BOOL)animated {
	[super viewDidAppear:animated];
	if (!self.hasScrolledToInitialBottom) {
		self.hasScrolledToInitialBottom = YES;
		[self scrollToBottomAnimated:NO];
	}
}

- (void)viewWillDisappear:(BOOL)animated {
	[self.inputField resignFirstResponder];
	[self cancelDictation];
	[super viewWillDisappear:animated];
}

- (void)viewDidDisappear:(BOOL)animated {
	[super viewDidDisappear:animated];
	// При переходе между полями на разных вкладках клавиатура может не закрыться.
	self.keyboardScreenFrame = CGRectZero;
	[self.view setNeedsLayout];
}

- (void)appInactive:(NSNotification *)note {
	[self cancelDictation];
}

- (void)viewDidLayoutSubviews {
	[super viewDidLayoutSubviews];
	[self layoutContentViews];
}

#pragma mark - Setup

- (void)setupBackgroundImageView {
	self.backgroundImageView = [[UIImageView alloc] initWithFrame:self.view.bounds];
	self.backgroundImageView.contentMode = UIViewContentModeScaleAspectFill;
	self.backgroundImageView.clipsToBounds = YES;
	self.backgroundImageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[self.view addSubview:self.backgroundImageView];
	[self refreshBackgroundImage];
}

// И ячейки сообщений (MAChatMessageCell/MAChatImageCell), и сам UITableView —
// прозрачные, поэтому обои снизу видно сквозь весь стек без доп. правок в
// ячейках; меняется только этот метод.
- (void)refreshBackgroundImage {
	UIImage *wallpaper = [[MAWallpaperStore sharedStore] wallpaperImage];
	self.backgroundImageView.image = wallpaper;
	self.backgroundImageView.hidden = (wallpaper == nil);
	self.view.backgroundColor = wallpaper ? [UIColor blackColor] : [MATheme sharedTheme].backgroundColor;
}

- (void)wallpaperDidChange:(NSNotification *)notification {
	[self refreshBackgroundImage];
}

- (void)setupTableView {
	self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
	self.tableView.dataSource = self;
	self.tableView.delegate = self;
	self.tableView.backgroundColor = [UIColor clearColor];
	self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
	// Перед изменением ширины запоминаем позицию в старой ленте вручную.
	self.tableView.autoresizingMask = UIViewAutoresizingNone;
	[self.tableView registerClass:[MAChatMessageCell class] forCellReuseIdentifier:kMessageCellIdentifier];
	[self.tableView registerClass:[MAChatImageCell class] forCellReuseIdentifier:kImageCellIdentifier];
	[self.view addSubview:self.tableView];

	// Тап по ленте убирает клавиатуру. cancelsTouchesInView = NO, чтобы не ломать
	// кнопки в ячейках (копировать/редактировать) и выделение.
	UITapGestureRecognizer *dismissTap = [[UITapGestureRecognizer alloc] initWithTarget:self
	                                                                               action:@selector(dismissKeyboardTapped)];
	dismissTap.cancelsTouchesInView = NO;
	[self.tableView addGestureRecognizer:dismissTap];

	self.emptyStateLabel = [[UILabel alloc] init];
	self.emptyStateLabel.numberOfLines = 0;
	self.emptyStateLabel.textAlignment = NSTextAlignmentCenter;
	self.emptyStateLabel.font = [UIFont systemFontOfSize:16];
	self.emptyStateLabel.textColor = [MATheme sharedTheme].secondaryTextColor;
	self.emptyStateLabel.backgroundColor = [UIColor clearColor];
	self.emptyStateLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[self.view addSubview:self.emptyStateLabel];
	self.welcomeMark = [[UIImageView alloc] init];
	[self.view addSubview:self.welcomeMark];
	[self updateEmptyState];
}

- (void)applyInputFieldTheme {
	MATheme *theme = [MATheme sharedTheme];
	UITextField *field = self.inputField;
	field.keyboardAppearance = theme.keyboardAppearance;
	field.textColor = theme.primaryTextColor;
	BOOL flat = theme.dark || theme.expressive;
	field.borderStyle = flat ? UITextBorderStyleNone : UITextBorderStyleRoundedRect;
	field.backgroundColor = theme.expressive ? theme.cellBackgroundColor : (theme.dark ? theme.cellSelectedColor : [UIColor clearColor]);
	field.layer.cornerRadius = theme.expressive ? 24 : (theme.dark ? 8 : 0);
	field.leftViewMode = flat ? UITextFieldViewModeAlways : UITextFieldViewModeNever;
	field.leftView.frame = CGRectMake(0, 0, theme.expressive ? 16 : 8, 1);
	field.rightViewMode = theme.expressive ? UITextFieldViewModeAlways : UITextFieldViewModeNever;
	field.font = [UIFont systemFontOfSize:theme.expressive ? 16 : 14];
	[self.plusButton setImage:(theme.expressive ? [MAMaterialArtwork button:MAMaterialAdd] : [UIImage imageNamed:@"Plus"]) forState:UIControlStateNormal];
	UIImage *sendImage = theme.expressive
		? [MAMaterialArtwork button:(self.isSending ? MAMaterialStop : MAMaterialSend)]
		: [UIImage imageNamed:(self.isSending ? @"MicRec" : @"Send")];
	[self.sendButton setImage:sendImage forState:UIControlStateNormal];
	self.plusButton.accessibilityLabel = MALocalizedString(@"Действия");
	self.sendButton.accessibilityLabel = MALocalizedString(self.isSending ? @"Остановить ответ" : @"Отправить");
	self.welcomeMark.image = theme.expressive ? [MAMaterialArtwork rosette] : nil;
	field.attributedPlaceholder = [[NSAttributedString alloc] initWithString:MALocalizedString(@"Сообщение…")
		attributes:@{NSForegroundColorAttributeName: theme.secondaryTextColor}];
}

- (void)setupInputBar {
	self.inputBar = [[UIView alloc] init];
	self.inputBar.backgroundColor = [MATheme sharedTheme].inputBarColor;
	self.inputBar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;

	// Кнопки — готовые круглые текстуры (Resources/Plus, Mic, MicRec, Send + @2x/@3x).
	// Сама картинка 28pt, а область нажатия — вся высота панели (см. layoutContentViews).
	self.plusButton = [UIButton buttonWithType:UIButtonTypeCustom];
	[self.plusButton addTarget:self action:@selector(plusTapped) forControlEvents:UIControlEventTouchUpInside];

	self.inputField = [[UITextField alloc] init];
	self.inputField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 8, 1)];
	self.inputField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
	self.inputField.rightView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 1)];
	self.inputField.delegate = self;
	self.inputField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
	self.inputField.returnKeyType = UIReturnKeySend;
	self.inputField.enablesReturnKeyAutomatically = YES;
	[self.inputField addTarget:self action:@selector(inputTextChanged) forControlEvents:UIControlEventEditingChanged];

	self.sendButton = [UIButton buttonWithType:UIButtonTypeCustom];
	[self applyInputFieldTheme];
	[self.sendButton addTarget:self action:@selector(sendOrStopTapped) forControlEvents:UIControlEventTouchUpInside];
	self.sendButton.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;

	self.micButton = [UIButton buttonWithType:UIButtonTypeCustom];
	self.micButton.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
	[self.micButton addTarget:self action:@selector(micTapped) forControlEvents:UIControlEventTouchUpInside];
	self.cancelVoiceButton = [UIButton buttonWithType:UIButtonTypeCustom];
	self.cancelVoiceButton.titleLabel.font = [UIFont boldSystemFontOfSize:14];
	[self.cancelVoiceButton addTarget:self action:@selector(cancelDictation) forControlEvents:UIControlEventTouchUpInside];
	self.voiceLabel = [[UILabel alloc] init];
	self.voiceLabel.backgroundColor = [UIColor clearColor];
	self.voiceLabel.textAlignment = NSTextAlignmentCenter;
	self.voiceLabel.font = [UIFont boldSystemFontOfSize:14];
	self.voiceLabel.adjustsFontSizeToFitWidth = YES;
	self.voiceMeter = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
	[self.inputBar addSubview:self.voiceLabel];
	[self.inputBar addSubview:self.voiceMeter];
	[self.inputBar addSubview:self.cancelVoiceButton];
	[self updateActionButtons];

	[self.inputBar addSubview:self.plusButton];
	[self.inputBar addSubview:self.inputField];
	[self.inputBar addSubview:self.micButton];
	[self.inputBar addSubview:self.sendButton];
	[self.view addSubview:self.inputBar];
}

- (void)setupAttachmentBar {
	self.attachmentBar = [[UIView alloc] init];
	self.attachmentBar.backgroundColor = [MATheme sharedTheme].inputBarColor;
	self.attachmentBar.hidden = YES;
	self.attachmentBar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;

	UIView *topBorder = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, 0.5)];
	topBorder.backgroundColor = [MATheme sharedTheme].inputBarBorderColor;
	topBorder.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleBottomMargin;
	topBorder.tag = 999;

	self.attachmentThumbnail = [[UIImageView alloc] init];
	self.attachmentThumbnail.contentMode = UIViewContentModeScaleAspectFill;
	self.attachmentThumbnail.clipsToBounds = YES;
	self.attachmentThumbnail.layer.cornerRadius = 6.0;
	self.attachmentThumbnail.layer.masksToBounds = YES;
	self.attachmentThumbnail.backgroundColor = [MATheme sharedTheme].thumbnailPlaceholderColor;

	self.attachmentRemoveButton = [UIButton buttonWithType:UIButtonTypeRoundedRect];
	[self.attachmentRemoveButton setTitle:MALocalizedString(@"Убрать фото") forState:UIControlStateNormal];
	[self.attachmentRemoveButton addTarget:self action:@selector(removePendingImage) forControlEvents:UIControlEventTouchUpInside];

	[self.attachmentBar addSubview:topBorder];
	[self.attachmentBar addSubview:self.attachmentThumbnail];
	[self.attachmentBar addSubview:self.attachmentRemoveButton];
	[self.view addSubview:self.attachmentBar];
}

- (void)layoutMessageList:(CGRect)frame {
	UITableView *list = self.tableView;
	CGFloat oldWidth = CGRectGetWidth(list.bounds);
	BOOL widthChanged = oldWidth != frame.size.width;
	if (!self.items.count || (!widthChanged && CGRectGetHeight(list.bounds) == frame.size.height)) {
		list.frame = frame;
		return;
	}
	BOOL atEnd = list.contentOffset.y + CGRectGetHeight(list.bounds) >= list.contentSize.height - 2;
	if (!widthChanged) {
		list.frame = frame;
		if (atEnd && !list.dragging && !list.decelerating) {
			list.contentOffset = CGPointMake(0, MAX(0, list.contentSize.height - frame.size.height));
		}
		return;
	}
	NSArray *visible = list.indexPathsForVisibleRows;
	NSIndexPath *anchor = (!atEnd && visible.count) ? visible[0] : nil;
	CGFloat delta = anchor ? list.contentOffset.y - CGRectGetMinY([list rectForRowAtIndexPath:anchor]) : 0;
	list.frame = frame;
	[list reloadData];
	[list layoutIfNeeded];
	CGFloat limit = MAX(0, list.contentSize.height - frame.size.height);
	CGFloat y = atEnd ? limit : 0;
	if (anchor && anchor.row < (NSInteger)self.items.count) {
		CGRect row = [list rectForRowAtIndexPath:anchor];
		y = MIN(limit, row.origin.y + MIN(delta, MAX(0, row.size.height - 1)));
	}
	list.contentOffset = CGPointMake(0, MAX(0, y));
}

- (void)layoutContentViews {
	CGRect bounds = MAUsableBounds(self.view);
	if (CGRectIsEmpty(bounds)) return;
	CGFloat width = MAContentWidth(bounds.size.width);
	CGFloat x = bounds.origin.x + floor((bounds.size.width - width) / 2);
	CGFloat attachmentHeight = self.pendingImage ? kAttachmentBarHeight : 0;

	BOOL expressive = [MATheme sharedTheme].expressive;
	CGFloat barHeight = MAComposerHeight(width, expressive);
	CGFloat bottomY = MAVisibleHeight(self.view, bounds, self.keyboardScreenFrame, barHeight);
	CGFloat inputBarY = MAX(0, bottomY - barHeight);
	if (inputBarY < attachmentHeight) attachmentHeight = 0;
	CGFloat attachmentBarY = inputBarY - attachmentHeight;

	self.inputBar.frame = CGRectMake(x, bounds.origin.y + inputBarY, width, barHeight);
	self.attachmentBar.frame = CGRectMake(x, bounds.origin.y + attachmentBarY, width, attachmentHeight);
	self.attachmentBar.hidden = (attachmentHeight == 0);
	[self layoutMessageList:CGRectMake(x, bounds.origin.y, width, attachmentBarY)];

	CGFloat labelWidth = MIN(480, MAX(1, width - 64));
	CGSize emptyStateSize = [self.emptyStateLabel sizeThatFits:CGSizeMake(labelWidth, CGFLOAT_MAX)];
	emptyStateSize.height = MIN(emptyStateSize.height, attachmentBarY);
	BOOL showMark = expressive && !self.emptyStateLabel.hidden && attachmentBarY >= emptyStateSize.height + 136;
	CGFloat labelY = bounds.origin.y + (attachmentBarY - emptyStateSize.height + (showMark ? 96 : 0)) / 2;
	self.welcomeMark.hidden = !showMark;
	self.welcomeMark.frame = CGRectMake(floor(CGRectGetMidX(bounds) - 40), labelY - 96, 80, 80);
	self.emptyStateLabel.frame = CGRectMake(floor(CGRectGetMidX(bounds) - labelWidth / 2), labelY, labelWidth, emptyStateSize.height);

	CGFloat margin = 8;
	CGFloat buttonWidth = (expressive || width >= 600) ? 48 : 40;
	CGFloat fieldInset = expressive ? 8 : 6;
	CGFloat edge = 4;

	CGFloat actionX = width - buttonWidth - edge;
	CGFloat fieldX = edge + buttonWidth + 2;

	self.plusButton.frame = CGRectMake(edge, 0, buttonWidth, barHeight);
	self.sendButton.frame = CGRectMake(actionX, 0, buttonWidth, barHeight);
	CGFloat micX = (self.isSending || self.sendButton.hidden) ? actionX : actionX - buttonWidth;
	self.micButton.frame = CGRectMake(micX, 0, buttonWidth, barHeight);
	self.inputField.frame = CGRectMake(fieldX, fieldInset, MAX(0, micX - 2 - fieldX), barHeight - fieldInset * 2);
	self.cancelVoiceButton.frame = CGRectMake(0, 0, 76, barHeight);
	CGFloat statusWidth = (self.isTranscribing ? width - edge : actionX) - 80;
	self.voiceLabel.frame = CGRectMake(76, self.isTranscribing ? 0 : -4, statusWidth, barHeight);
	self.voiceMeter.frame = CGRectMake(82, barHeight / 2 + 9, statusWidth - 12, 8);

	if (attachmentHeight > 0) {
		CGFloat thumbSize = kAttachmentBarHeight - 2 * margin;
		self.attachmentThumbnail.image = self.pendingImage;
		self.attachmentThumbnail.frame = CGRectMake(margin, margin, thumbSize, thumbSize);
		[self.attachmentRemoveButton sizeToFit];
		CGFloat removeX = margin * 2 + thumbSize;
		self.attachmentRemoveButton.frame = CGRectMake(removeX, (kAttachmentBarHeight - 30) / 2.0,
		                                                MIN(240, width - removeX - margin), 30);
	}
}

#pragma mark - Keyboard

- (void)keyboardWillChangeFrame:(NSNotification *)notification {
	if (!self.view.window || !self.inputField.isFirstResponder) return;
	self.keyboardScreenFrame = [notification.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
	[self animateKeyboardChangeWithNotification:notification];
}

- (void)keyboardWillHide:(NSNotification *)notification {
	if (CGRectIsEmpty(self.keyboardScreenFrame)) return;
	self.keyboardScreenFrame = CGRectZero;
	[self animateKeyboardChangeWithNotification:notification];
}

- (void)animateKeyboardChangeWithNotification:(NSNotification *)notification {
	NSDictionary *info = notification.userInfo;
	NSTimeInterval duration = [info[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
	NSInteger curve = [info[UIKeyboardAnimationCurveUserInfoKey] integerValue];

	[UIView animateWithDuration:duration
	                      delay:0
	                    options:(curve << 16)
	                 animations:^{
		[self layoutContentViews];
	}
	                 completion:^(BOOL finished) {
		[self scrollToBottomAnimated:NO];
	}];
}

#pragma mark - Отправка сообщения (текст и/или фото)

- (void)setPendingImage:(UIImage *)pendingImage {
	_pendingImage = pendingImage;
	[self layoutContentViews];
	[self updateActionButtons];
}

- (void)removePendingImage {
	self.pendingImage = nil;
}

- (void)sendOrStopTapped {
	if (self.isSending) [self finishReply];
	else [self sendTapped];
}

- (void)showReplyText:(NSString *)text {
	if (!text.length || [self.partialReply.message.content isEqualToString:text]) return;
	UITableView *table = self.tableView;
	CGPoint offset = table.contentOffset;
	BOOL follow = !table.dragging && !table.decelerating &&
		offset.y + table.bounds.size.height >= table.contentSize.height - 24;
	MAMessage *message = [MAMessage messageWithRole:MAMessageRoleAssistant content:text];
	MAChatItem *item = [MAChatItem textItemWithMessage:message];
	NSUInteger row = self.partialReply ? [self.items indexOfObjectIdenticalTo:self.partialReply] : NSNotFound;
	self.partialReply = item;
	if (row == NSNotFound) {
		[self.items addObject:item];
		[table reloadData];
	} else {
		self.items[row] = item;
		NSIndexPath *path = [NSIndexPath indexPathForRow:row inSection:0];
		BOOL animations = [UIView areAnimationsEnabled];
		[UIView setAnimationsEnabled:NO];
		[table reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];
		[UIView setAnimationsEnabled:animations];
	}
	[table layoutIfNeeded];
	if (follow) table.contentOffset = CGPointMake(0, MAX(0,table.contentSize.height-table.bounds.size.height));
	else if (!table.dragging && !table.decelerating)
		table.contentOffset = CGPointMake(0, MIN(offset.y, MAX(0,table.contentSize.height-table.bounds.size.height)));
}

- (void)finishReply {
	if (!self.isSending) return;
	++self.replyGeneration;
	[self.replyTask cancel];
	self.replyTask = nil;
	// Commit a partial answer once on Stop or interruption. Never speak it.
	if (self.partialReply) [self persistCurrentSession];
	self.partialReply = nil;
	self.isSending = NO;
	[self applyInputFieldTheme];
	[self updateActionButtons];
}

- (void)sendTapped {
	if (self.recordTimer || self.isTranscribing) return;
	NSString *text = [self.inputField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
	UIImage *image = self.pendingImage;
	if (text.length == 0 && !image) return;
	if (self.isSending) return;

	id<MAProvider> provider = [MAProviderRegistry sharedRegistry].activeProvider;
	if (!provider) {
		[self showAlertWithTitle:MALocalizedString(@"Нет провайдера") message:MALocalizedString(@"Выбери провайдера кнопкой сверху или в Settings.")];
		return;
	}

	// Озвучиваем ответ, если включено «Озвучивать все ответы» или вопрос
	// был надиктован голосом. Старую озвучку при новом сообщении обрываем.
	[[MAVoiceService sharedService] stopSpeaking];
	BOOL dictated = self.nextSendIsVoice;
	BOOL speakReply = dictated || [MAVoiceService sharedService].autoSpeak;
	MATTSVoice requestedVoice = [MASpeechOptions chat].voice;
	self.nextSendIsVoice = NO;

	MAMessage *userMessage = [MAMessage messageWithRole:MAMessageRoleUser content:text image:image];
	[self.items addObject:[MAChatItem textItemWithMessage:userMessage]];
	self.inputField.text = @"";
	self.pendingImage = nil; // заодно обновит кнопки справа
	[self updateActionButtons];
	[self updateEmptyState];
	[self revealLatestItem];
	[self persistCurrentSession];

	self.isSending = YES;
	NSUInteger generation = ++self.replyGeneration;
	[self applyInputFieldTheme];
	[self updateActionButtons];

	NSArray *historySnapshot = [self providerMessages];

	// «Инструкция» из Settings уходит первым системным сообщением. Только в запрос:
	// в ленту и в сохранённую историю оно не попадает, поэтому правка инструкции
	// действует и на старые беседы, которые продолжаешь.
	NSString *instructions = [[MAInstructionsStore sharedStore] activeInstructions];
	if (instructions.length > 0) {
		NSMutableArray *withInstructions = [NSMutableArray arrayWithCapacity:historySnapshot.count + 1];
		[withInstructions addObject:[MAMessage messageWithRole:MAMessageRoleSystem content:instructions]];
		[withInstructions addObjectsFromArray:historySnapshot];
		historySnapshot = withInstructions;
	}

	__weak typeof(self) weakSelf = self;
	MAProviderProgress progress = nil;
	if ([MAChatStream enabled]) progress = ^(NSString *partial) {
		__strong typeof(weakSelf) chat = weakSelf;
		if (chat && chat.replyGeneration == generation) [chat showReplyText:partial];
	};
	id<MACancellableRequest> task = [provider sendMessages:historySnapshot progress:progress completion:^(NSString *replyText, NSError *error) {
		__strong typeof(weakSelf) strongSelf = weakSelf;
		if (!strongSelf || generation != strongSelf.replyGeneration) return;
		strongSelf.replyTask = nil;
		if (!error) [strongSelf showReplyText:replyText];
		[strongSelf finishReply];
		if (error) {
			[strongSelf showAlertWithTitle:MALocalizedString(@"Ошибка") message:error.localizedDescription];
			return;
		}

		// Не отправляем запоздалый ответ другому синтезатору после смены настроек.
		if (speakReply && [MASpeechOptions chat].voice == requestedVoice &&
		    (dictated || [MAVoiceService sharedService].autoSpeak) && strongSelf.view.window) {
			[[MAVoiceService sharedService] speakText:replyText];
		}
	}];
	if (generation == self.replyGeneration) self.replyTask = task;
}

#pragma mark - Голос

- (BOOL)shouldShowSendButton {
	if (self.isSending) return YES;
	if (self.recordTimer || self.isTranscribing) return NO;

	NSString *text = [self.inputField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
	return text.length > 0 || self.pendingImage != nil;
}

- (void)updateActionButtons {
	MAVoiceService *voice = [MAVoiceService sharedService];

	// Красный микрофон — идёт запись или ИИ говорит: тап по кнопке всё остановит.
	BOOL busy = self.recordTimer || self.isTranscribing;
	BOOL stopState = self.recordTimer || voice.speaking;
	BOOL expressive = [MATheme sharedTheme].expressive;
	UIImage *mic = expressive ? [MAMaterialArtwork button:(stopState ? MAMaterialStop : MAMaterialMic)]
		: [UIImage imageNamed:(stopState ? @"MicRec" : @"Mic")];
	[self.micButton setImage:mic forState:UIControlStateNormal];
	self.micButton.accessibilityLabel = MALocalizedString(stopState ? @"Остановить" : @"Микрофон");
	BOOL wasHidden = self.sendButton.hidden;
	self.sendButton.hidden = ![self shouldShowSendButton];
	if (expressive && wasHidden != self.sendButton.hidden && !busy) {
		if (wasHidden) [MAMaterialMotion pop:self.sendButton];
		[MAMaterialMotion slide:self.micButton fromOffset:wasHidden ? 48 : -48];
	}
	self.micButton.hidden = self.isTranscribing || self.isSending;
	self.inputField.hidden = self.plusButton.hidden = busy;
	self.cancelVoiceButton.hidden = self.voiceLabel.hidden = !busy;
	self.voiceMeter.hidden = !self.recordTimer;
	[self.cancelVoiceButton setTitle:MALocalizedString(@"Отмена") forState:UIControlStateNormal];
	[self.cancelVoiceButton setTitleColor:[MATheme sharedTheme].actionColor forState:UIControlStateNormal];
	self.voiceLabel.textColor = [MATheme sharedTheme].primaryTextColor;
	self.voiceMeter.progressTintColor = [MATheme sharedTheme].accentColor;
	if (self.isTranscribing) self.voiceLabel.text = MALocalizedString(@"Распознаю…");
	[self.view setNeedsLayout];
}

- (void)inputTextChanged {
	if (!self.inputField.text.length) self.nextSendIsVoice = NO;
	[self updateActionButtons];
}

- (void)voiceStateDidChange:(NSNotification *)notification {
	if (self.recordTimer && ![MAVoiceService sharedService].recording) {
		[self.recordTimer invalidate];
		self.recordTimer = nil;
	}
	[self updateActionButtons];
}

// Тему сменили в настройках: перекрашиваем панели и перерисовываем переписку
// (пузыри и цвет текста берутся из темы при настройке ячейки).
- (void)themeDidChange:(NSNotification *)notification {
	MATheme *theme = [MATheme sharedTheme];
	[self refreshBackgroundImage];
	self.emptyStateLabel.textColor = theme.secondaryTextColor;
	self.inputBar.backgroundColor = theme.inputBarColor;
	self.attachmentBar.backgroundColor = theme.inputBarColor;
	[self.attachmentBar viewWithTag:999].backgroundColor = theme.inputBarBorderColor;
	self.attachmentThumbnail.backgroundColor = theme.thumbnailPlaceholderColor;
	[self applyInputFieldTheme];
	[self updateTitleWithActiveProvider];
	[self updateActionButtons];
	[self.tableView reloadData];
}

// Режим инкогнито переключили, пока чат открыт. Если в ленте уже есть
// переписка, она с этого момента больше не обновляется в истории (то, что
// успело сохраниться до переключения, остаётся как было).
- (void)incognitoDidChange:(NSNotification *)notification {
	if ([MAPrivacySettings sharedSettings].incognito && self.items.count > 0) {
		self.incognitoConversation = YES;
		self.currentSession = nil;
	}
	[self updateTitleWithActiveProvider]; // значок в заголовке и текст пустого чата
}

// Язык интерфейса сменили, пока чат открыт: обновляем подписи, не трогая переписку.
- (void)languageDidChange:(NSNotification *)notification {
	self.navigationItem.rightBarButtonItem.title = MALocalizedString(@"Провайдер");
	self.navigationItem.leftBarButtonItem.accessibilityLabel = MALocalizedString(@"Новый чат");
	[self applyInputFieldTheme];
	[self.attachmentRemoveButton setTitle:MALocalizedString(@"Убрать фото") forState:UIControlStateNormal];
	[self updateTitleWithActiveProvider]; // заодно перерисует приветствие пустого чата
	[self.view setNeedsLayout];
}

- (void)cancelDictation {
	if (!self.recordTimer && !self.isTranscribing) return;
	self.dictationGeneration++;
	[self.recordTimer invalidate];
	self.recordTimer = nil;
	MAVoiceService *voice = [MAVoiceService sharedService];
	if (self.isTranscribing) [voice cancelTranscription];
	self.isTranscribing = NO;
	[voice cancelRecording];
	[self updateActionButtons];
}

- (void)updateRecording:(NSTimer *)timer {
	MAVoiceService *voice = [MAVoiceService sharedService];
	NSTimeInterval seconds = voice.recordingDuration;
	self.voiceMeter.progress = voice.recordingLevel;
	int limit = MASttEngineMaxSeconds();
	self.voiceLabel.text = [NSString stringWithFormat:@"%@  0:%02d / 0:%02d",
		MALocalizedString(@"Запись"), (int)seconds, limit];
	if (seconds >= limit) [self micTapped];
}

- (void)insertDictation:(NSString *)text {
	NSString *draft = self.inputField.text ?: @"";
	NSRange range = self.dictationRange;
	if (NSMaxRange(range) > draft.length) range = NSMakeRange(draft.length, 0);
	NSString *before = [draft substringToIndex:range.location];
	NSString *after = [draft substringFromIndex:NSMaxRange(range)];
	NSCharacterSet *spaces = [NSCharacterSet whitespaceAndNewlineCharacterSet];
	BOOL left = before.length && ![spaces characterIsMember:[before characterAtIndex:before.length - 1]];
	BOOL right = after.length && ![spaces characterIsMember:[after characterAtIndex:0]] &&
		![[NSCharacterSet punctuationCharacterSet] characterIsMember:[after characterAtIndex:0]];
	NSString *insert = [NSString stringWithFormat:@"%@%@%@", left ? @" " : @"", text, right ? @" " : @""];
	self.inputField.text = [draft stringByReplacingCharactersInRange:range withString:insert];
	self.nextSendIsVoice = YES;
	[self updateActionButtons];
	[self.inputField becomeFirstResponder];
	UITextPosition *caret = [self.inputField positionFromPosition:self.inputField.beginningOfDocument
		offset:range.location + insert.length];
	if (caret) self.inputField.selectedTextRange = [self.inputField textRangeFromPosition:caret toPosition:caret];
}

- (void)micTapped {
	MAVoiceService *voice = [MAVoiceService sharedService];

	if (voice.speaking) {
		[voice stopSpeaking];
		return;
	}
	if (self.isTranscribing) return;

	__weak typeof(self) weakSelf = self;
	if (self.recordTimer) {
		[self.recordTimer invalidate];
		self.recordTimer = nil;
		NSUInteger generation = self.dictationGeneration;
		self.isTranscribing = YES;
		[self updateActionButtons];
		[voice finishRecordingAndTranscribe:^(NSString *text, NSError *error) {
			__strong typeof(weakSelf) strongSelf = weakSelf;
			if (!strongSelf || generation != strongSelf.dictationGeneration) return;

			strongSelf.isTranscribing = NO;
			[strongSelf updateActionButtons];

			if (error) {
				[strongSelf showAlertWithTitle:MALocalizedString(@"Голос") message:error.localizedDescription];
				return;
			}
			[strongSelf insertDictation:text];
		}];
		return;
	}

	if (voice.recording) return;
	self.dictationGeneration++;
	self.dictationRange = NSMakeRange(self.inputField.text.length, 0);
	UITextRange *selection = self.inputField.selectedTextRange;
	if (self.inputField.isFirstResponder && selection) {
		NSInteger start = [self.inputField offsetFromPosition:self.inputField.beginningOfDocument toPosition:selection.start];
		NSInteger length = [self.inputField offsetFromPosition:selection.start toPosition:selection.end];
		if (start >= 0 && length >= 0) self.dictationRange = NSMakeRange(start, length);
	}
	[self.inputField resignFirstResponder];
	[voice startRecordingWithCompletion:^(NSError *error) {
		__strong typeof(weakSelf) owner = weakSelf;
		if (!owner) return;
		if (error) {
			[owner showAlertWithTitle:MALocalizedString(@"Голос") message:error.localizedDescription];
			return;
		}
		owner.recordTimer = [NSTimer timerWithTimeInterval:0.1 target:owner selector:@selector(updateRecording:) userInfo:nil repeats:YES];
		[[NSRunLoop mainRunLoop] addTimer:owner.recordTimer forMode:NSRunLoopCommonModes];
		[owner updateRecording:owner.recordTimer];
		[owner updateActionButtons];
	}];
}

#pragma mark - История (автосохранение и сброс на новый чат)

- (void)savedInAnotherPane:(NSNotification *)note {
	// На iPad одна сессия может быть открыта в основной вкладке и в истории.
	if (note.object != self.currentSession || self.incognitoConversation || self.isSending) return;
	NSArray *messages = self.currentSession.messages;
	NSArray *previous = [self providerMessages];
	if ([previous isEqualToArray:messages]) return;
	if (messages.count >= previous.count &&
	    [[messages subarrayWithRange:NSMakeRange(0, previous.count)] isEqualToArray:previous]) {
		for (NSUInteger i = previous.count; i < messages.count; ++i)
			[self.items addObject:[MAChatItem textItemWithMessage:messages[i]]];
	} else {
		[self.items removeAllObjects];
		for (MAMessage *message in messages) [self.items addObject:[MAChatItem textItemWithMessage:message]];
	}
	[self updateEmptyState];
	[self.tableView reloadData];
	[self scrollToBottomAnimated:NO];
}

// Создаём сессию при первом сообщении и обновляем заголовок по первой реплике.
- (void)persistCurrentSession {
	NSArray *providerMessages = [self providerMessages];
	if (providerMessages.count == 0) return;
	if ([self shouldSkipPersisting]) return;

	if (!self.currentSession) {
		self.currentSession = [[MAChatSession alloc] init];
	}
	self.currentSession.messages = providerMessages;
	self.currentSession.updatedAt = [NSDate date];
	self.currentSession.title = [self titleFromProviderMessages:providerMessages];

	[[MAChatHistoryStore sharedStore] saveSession:self.currentSession];
}

// YES, если эту переписку нельзя писать в историю: включён режим инкогнито
// или беседа уже шла в нём. Попутно запоминает, что беседа «инкогнито», чтобы
// после выключения режима она не попала в историю вместе со всем, что в ней было.
- (BOOL)shouldSkipPersisting {
	if ([MAPrivacySettings sharedSettings].incognito) {
		if (self.items.count > 0) self.incognitoConversation = YES;
		return YES;
	}
	return self.incognitoConversation;
}

// Беседа идёт «не для записи»: для значка в заголовке.
- (BOOL)isIncognitoNow {
	return [MAPrivacySettings sharedSettings].incognito || self.incognitoConversation;
}

- (NSString *)titleFromProviderMessages:(NSArray *)messages {
	for (MAMessage *message in messages) {
		if (message.role == MAMessageRoleUser && message.content.length > 0) {
			NSString *trimmed = [message.content stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
			if (trimmed.length > 40) {
				trimmed = [[trimmed substringToIndex:40] stringByAppendingString:@"…"];
			}
			return trimmed;
		}
	}
	return @"Новый чат";
}

- (void)newChatTapped {
	[self finishReply];
	[self cancelDictation];
	[[MAVoiceService sharedService] stopSpeaking];
	if (self.items.count == 0) return; // уже чистый лист — сбрасывать нечего

	void (^reset)(void) = ^{
		self.items = [NSMutableArray array];
		self.currentSession = nil;
		self.incognitoConversation = NO; // чистый лист: дальше решает сам переключатель
		self.pendingImage = nil;
		[self updateTitleWithActiveProvider]; // заодно обновит пустое состояние
		[self.tableView reloadData];
	};
	if ([MATheme sharedTheme].expressive) {
		[MAMaterialMotion fade:self.view];
		reset();
		[self.view layoutIfNeeded];
		[MAMaterialMotion pop:self.welcomeMark];
	} else {
		[UIView transitionWithView:self.tableView duration:0.6 options:UIViewAnimationOptionTransitionCurlUp
			animations:reset completion:nil];
	}
}

// История для LLM собирается только из текстовых элементов ленты — карточки
// со сгенерированными картинками (MAChatItemKindImage, результат /generateImage)
// в неё не попадают. А вот фото, которое пользователь сам прикрепил к
// сообщению, — это MAMessage.image внутри обычного текстового item'а, и оно
// уходит провайдеру как часть запроса (см. MAOpenAICompatibleProvider/MAClaudeProvider).
- (NSArray *)providerMessages {
	NSMutableArray *messages = [NSMutableArray array];
	for (MAChatItem *item in self.items) {
		if (item.kind == MAChatItemKindText && item.message) {
			[messages addObject:item.message];
		}
	}
	return messages;
}

#pragma mark - Редактирование сообщения

// Правит уже отправленное сообщение пользователя. Само сообщение и всё, что
// шло после него в ленте (включая ответ ассистента на него), убирается —
// иначе редактирование могло бы оставить в истории ответ, который относится
// к уже не существующему тексту. Текст/фото возвращаются в поле ввода,
// дальше это обычное новое сообщение: можно поправить и отправить заново.
- (void)beginEditingMessageAtIndex:(NSInteger)index {
	[self cancelDictation];
	if (self.isSending) return; // не мешаем уже идущему запросу
	if (index < 0 || index >= (NSInteger)self.items.count) return;

	MAChatItem *item = self.items[index];
	if (item.kind != MAChatItemKindText || item.message.role != MAMessageRoleUser) return;

	MAMessage *message = item.message;
	NSRange rangeToRemove = NSMakeRange(index, self.items.count - index);
	[self.items removeObjectsInRange:rangeToRemove];

	self.inputField.text = message.content;
	self.nextSendIsVoice = NO;
	self.pendingImage = message.image;
	[self updateActionButtons];

	[self updateEmptyState];
	[self.tableView reloadData];
	[self layoutContentViews];

	if (self.items.count == 0) {
		// В боковой панели строка остаётся доступной до повторной отправки черновика.
		if (self.openedFromHistory && UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad && self.currentSession) {
			[self.inputField becomeFirstResponder];
			return;
		}
		// Удалили вообще всё — хранить в истории пустую сессию незачем,
		// убираем её целиком, как будто беседы и не было. В инкогнито историю
		// не трогаем: сохранённая беседа, открытая из истории, остаётся на месте.
		if (self.currentSession && ![self shouldSkipPersisting]) {
			[[MAChatHistoryStore sharedStore] deleteSession:self.currentSession];
		}
		self.currentSession = nil;
		self.incognitoConversation = NO;
		[self updateTitleWithActiveProvider];
	} else {
		[self persistCurrentSession];
	}

	[self.inputField becomeFirstResponder];
}

#pragma mark - Меню "+"

- (void)openCall {
	if (self.isSending || self.recordTimer || self.isTranscribing) return;
	[[MAVoiceService sharedService] stopSpeaking];
	__weak typeof(self) weakSelf = self;
	MACallViewController *call = [[MACallViewController alloc] initWithHistory:[self providerMessages]
		onExchange:^(MAMessage *question, MAMessage *answer) {
			__strong typeof(weakSelf) chat = weakSelf;
			if (!chat) return;
			[chat.items addObject:[MAChatItem textItemWithMessage:question]];
			[chat.items addObject:[MAChatItem textItemWithMessage:answer]];
			[chat persistCurrentSession];
			[chat updateEmptyState];
			[chat.tableView reloadData];
			[chat scrollToBottomAnimated:NO];
		}];
	UINavigationController *nav = [[MACallNavigationController alloc] initWithRootViewController:call];
	nav.navigationBarHidden = YES;
	nav.modalPresentationStyle = UIModalPresentationFullScreen;
	[self presentViewController:nav animated:YES completion:nil];
}

- (void)plusTapped {
	[self.inputField resignFirstResponder];

	NSMutableArray *titles = [NSMutableArray array];
	NSMutableArray *actions = [NSMutableArray array];
	__weak typeof(self) weakSelf = self;

	if (!self.isSending) {
		[titles addObject:MALocalizedString(@"Голосовой звонок")];
		[actions addObject:[^{ [weakSelf openCall]; } copy]];
		[titles addObject:MALocalizedString(@"Сгенерировать фото")];
		[actions addObject:[^{ [weakSelf startImageGenerationFromInputField]; } copy]];
	}

	if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) {
		[titles addObject:MALocalizedString(@"Сделать фото")];
		[actions addObject:[^{ [weakSelf presentImagePickerWithSourceType:UIImagePickerControllerSourceTypeCamera]; } copy]];
	}
	if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary]) {
		[titles addObject:MALocalizedString(@"Прикрепить фото из галереи")];
		[actions addObject:[^{ [weakSelf presentImagePickerWithSourceType:UIImagePickerControllerSourceTypePhotoLibrary]; } copy]];
	}

	self.plusMenuActions = actions;

	UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:nil
	                                                     delegate:self
	                                            cancelButtonTitle:nil
	                                       destructiveButtonTitle:nil
	                                            otherButtonTitles:nil];
	for (NSString *title in titles) {
		[sheet addButtonWithTitle:title];
	}
	sheet.tag = 100; // отличаем от action sheet выбора провайдера
	[[MATheme sharedTheme] styleActionSheet:sheet];
	NSInteger cancelIndex = [sheet addButtonWithTitle:MALocalizedString(@"Отмена")];
	sheet.cancelButtonIndex = cancelIndex;
	MAShowSheet(sheet, self.view, self.plusButton);
}

- (void)startImageGenerationFromInputField {
	NSString *prompt = [self.inputField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
	if (prompt.length == 0) {
		[self showAlertWithTitle:MALocalizedString(@"Пустой запрос") message:MALocalizedString(@"Сначала напиши в поле ввода, что за фото нужно.")];
		return;
	}
	[self startImageGenerationWithPrompt:prompt];
	self.nextSendIsVoice = NO;
}

- (void)presentImagePickerWithSourceType:(UIImagePickerControllerSourceType)sourceType {
	UIImagePickerController *picker = [[UIImagePickerController alloc] init];
	picker.sourceType = sourceType;
	picker.delegate = self;
	picker.allowsEditing = NO;
	_photoPresenter = [[MAPhotoPresenter alloc] init];
	[_photoPresenter showPicker:picker inController:self anchor:self.plusButton];
}

#pragma mark - UIImagePickerControllerDelegate

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary *)info {
	UIImage *image = info[UIImagePickerControllerOriginalImage];
	[_photoPresenter closePicker:picker];
	if (image) {
		self.pendingImage = image;
	}
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
	[_photoPresenter closePicker:picker];
}

- (void)startImageGenerationWithPrompt:(NSString *)prompt {
	if (prompt.length == 0) return;

	id<MAImageProvider> provider = [MAImageProviderRegistry sharedRegistry].activeProvider;
	if (!provider) {
		[self showAlertWithTitle:MALocalizedString(@"Нет провайдера изображений")
		                  message:MALocalizedString(@"Настрой OpenAI (DALL·E), OpenRouter или Custom в Settings → Изображения.")];
		return;
	}

	// Описание уходит в чат как обычное сообщение пользователя...
	MAMessage *userMessage = [MAMessage messageWithRole:MAMessageRoleUser content:prompt];
	[self.items addObject:[MAChatItem textItemWithMessage:userMessage]];

	// ...а ниже — карточка с результатом генерации (сперва спиннер).
	MAChatItem *imageItem = [MAChatItem imageItemWithPrompt:prompt];
	[self.items addObject:imageItem];

	self.inputField.text = @"";
	[self updateActionButtons];
	[self updateEmptyState];
	[self revealLatestItem];
	[self persistCurrentSession];

	__weak typeof(self) weakSelf = self;
	[provider generateImageWithPrompt:prompt size:@"1024x1024" completion:^(UIImage *image, NSError *error) {
		__strong typeof(weakSelf) strongSelf = weakSelf;
		if (!strongSelf) return;

		imageItem.isLoading = NO;
		if (error) {
			imageItem.errorMessage = error.localizedDescription ?: MALocalizedString(@"Не удалось сгенерировать изображение");
		} else {
			imageItem.image = image;
		}

		[strongSelf.tableView reloadData];
		[strongSelf scrollToBottomAnimated:YES];
	}];
}

- (void)revealLatestItem {
	_appearingItem = (self.view.window && [MAMaterialMotion enabled]) ? self.items.lastObject : nil;
	_revealDeadline = CACurrentMediaTime() + .7;
	[self.tableView reloadData];
	[self scrollToBottomAnimated:YES];
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
	[cell.contentView.layer removeAnimationForKey:@"ma.reveal"];
	if (_appearingItem && self.items[indexPath.row] == _appearingItem) {
		_appearingItem = nil;
		if (CACurrentMediaTime() < _revealDeadline) [MAMaterialMotion reveal:cell.contentView offset:18];
	}
}

- (void)scrollToBottomAnimated:(BOOL)animated {
	if (self.items.count == 0) return;
	NSIndexPath *lastIndexPath = [NSIndexPath indexPathForRow:self.items.count - 1 inSection:0];
	[self.tableView scrollToRowAtIndexPath:lastIndexPath atScrollPosition:UITableViewScrollPositionBottom animated:animated];
}

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
	MAShowMessage(self.view, title, message);
}

#pragma mark - Провайдер чата (меню в navigation bar)

- (void)updateTitleWithActiveProvider {
	id<MAProvider> provider = [MAProviderRegistry sharedRegistry].activeProvider;
	NSString *title = provider ? [NSString stringWithFormat:@"MintAI — %@", provider.displayName] : @"MintAI";
	self.title = [self isIncognitoNow] ? [@"🕶 " stringByAppendingString:title] : title;
	if (!self.openedFromHistory) self.navigationController.tabBarItem.title = MALocalizedString(@"Чат");
	if ([MATheme sharedTheme].expressive) [self.navigationController.view setNeedsLayout];
	[self updateEmptyState];
}

// Плейсхолдер "Привет! Я <провайдер> / Напиши сообщение." по центру ленты,
// пока не отправлено ни одного сообщения. Прячется сразу же, как в -items
// попадает первый item (текстовый или карточка генерации фото).
- (void)updateEmptyState {
	id<MAProvider> provider = [MAProviderRegistry sharedRegistry].activeProvider;
	NSString *providerName = provider.displayName;
	MATheme *theme = [MATheme sharedTheme];
	self.emptyStateLabel.font = [UIFont systemFontOfSize:16];
	self.emptyStateLabel.textColor = theme.secondaryTextColor;
	if (theme.expressive) {
		NSString *title = MALocalizedString(@"Чем помочь?");
		NSString *subtitle = providerName.length ? providerName : MALocalizedString(@"Выберите провайдера");
		if ([self isIncognitoNow]) subtitle = [subtitle stringByAppendingFormat:@"\n%@", MALocalizedString(@"Режим инкогнито: беседа не сохраняется")];
		NSMutableAttributedString *greeting = [[NSMutableAttributedString alloc] initWithString:title
			attributes:@{NSFontAttributeName: [UIFont boldSystemFontOfSize:26], NSForegroundColorAttributeName: theme.primaryTextColor}];
		[greeting appendAttributedString:[[NSAttributedString alloc] initWithString:[@"\n" stringByAppendingString:subtitle]
			attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:16], NSForegroundColorAttributeName: theme.secondaryTextColor}]];
		self.emptyStateLabel.attributedText = greeting;
	} else if (providerName.length > 0) {
		self.emptyStateLabel.text = [NSString stringWithFormat:MALocalizedString(@"Привет! Я \"%@\"\nНапиши сообщение."), providerName];
	} else {
		self.emptyStateLabel.text = MALocalizedString(@"Выберите провайдера");
	}
	if (!theme.expressive && [self isIncognitoNow]) {
		self.emptyStateLabel.text = [self.emptyStateLabel.text stringByAppendingFormat:@"\n\n🕶 %@", MALocalizedString(@"Режим инкогнито: беседа не сохраняется")];
	}
	self.emptyStateLabel.hidden = (self.items.count > 0);
	[self.view setNeedsLayout]; // высота текста могла измениться (строка про инкогнито)
}

- (void)showProviderPicker {
	[self.inputField resignFirstResponder];
	MAProvidersSettingsViewController *picker = [[MAProvidersSettingsViewController alloc] initWithKind:MAProvidersKindChat];
	picker.quickSelection = YES;
	[self.navigationController pushViewController:picker animated:YES];
}

#pragma mark - UIActionSheetDelegate

- (void)actionSheet:(UIActionSheet *)actionSheet didDismissWithButtonIndex:(NSInteger)buttonIndex {
	if (buttonIndex == actionSheet.cancelButtonIndex) return;

	if (actionSheet.tag == 100) {
		// Меню "+": какая кнопка — такой и заранее сохранённый блок-действие.
		if (buttonIndex >= 0 && buttonIndex < (NSInteger)self.plusMenuActions.count) {
			void (^action)(void) = self.plusMenuActions[buttonIndex];
			if (action) action();
		}
		self.plusMenuActions = nil;
	}
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
	return self.items.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
	MAChatItem *item = self.items[indexPath.row];

	if (item.kind == MAChatItemKindImage) {
		MAChatImageCell *cell = [tableView dequeueReusableCellWithIdentifier:kImageCellIdentifier forIndexPath:indexPath];
		[cell configureWithItem:item tableViewWidth:tableView.bounds.size.width];
		return cell;
	}

	MAChatMessageCell *cell = [tableView dequeueReusableCellWithIdentifier:kMessageCellIdentifier forIndexPath:indexPath];

	void (^editHandler)(void) = nil;
	if (item.message.role == MAMessageRoleUser) {
		NSInteger row = indexPath.row;
		__weak typeof(self) weakSelf = self;
		editHandler = ^{
			[weakSelf beginEditingMessageAtIndex:row];
		};
	}
	[cell configureWithMessage:item.message editHandler:editHandler tableViewWidth:tableView.bounds.size.width];
	return cell;
}

#pragma mark - UITableViewDelegate

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
	MAChatItem *item = self.items[indexPath.row];
	if (item.kind == MAChatItemKindImage) {
		return [MAChatImageCell heightForItem:item tableViewWidth:tableView.bounds.size.width];
	}
	return [MAChatMessageCell heightForMessage:item.message tableViewWidth:tableView.bounds.size.width];
}

#pragma mark - Скрытие клавиатуры

- (void)dismissKeyboardTapped {
	[self.inputField resignFirstResponder];
}

// Начали листать ленту — клавиатура уходит (UITableView.keyboardDismissMode есть только с iOS 7).
- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
	if (scrollView == self.tableView && self.inputField.isFirstResponder) {
		[self.inputField resignFirstResponder];
	}
}

#pragma mark - UITextFieldDelegate

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
	[self sendTapped];
	return YES;
}

@end
