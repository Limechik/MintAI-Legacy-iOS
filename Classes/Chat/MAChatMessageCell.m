#import "MAChatMessageCell.h"
#import "MAAdaptiveLayout.h"
#import "MAMessage.h"
#import "MAMarkdownRenderer.h"
#import "MAPhotoBubbleView.h"
#import "MATheme.h"
#import "MAMaterialArtwork.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kBubbleMaxWidthRatio = 0.75;
static const CGFloat kBubbleMarginOuter = 8;
static const CGFloat kBubbleGap = 4;        // зазор между пузырём с фото и пузырём с текстом

// Вертикальный паддинг внутри пузыря одинаков для обеих текстур — верх/низ
// у bubbleMine.png и bubbleSomeone.png симметричны.
static const CGFloat kBubblePaddingTop = 10;
static const CGFloat kBubblePaddingBottom = 12;

// Горизонтальный паддинг несимметричен: со стороны "хвостика" текстуры
// нужно больше отступа, чтобы текст не наезжал на скругление рядом с ним
// (см. cap insets ниже — там же и сама ширина хвостика).
static const CGFloat kBubblePaddingNearTail = 16;
static const CGFloat kBubblePaddingFarFromTail = 12;

// Время отправки — мелкая серая подпись под пузырём, выровненная по той же
// стороне, что и сам пузырь (справа у моих сообщений, слева у чужих).
// Рядом с ней — кнопка "копировать" (значок двух карточек, у обоих типов
// сообщений) и кнопка "редактировать" (значок карандаша, только у моих
// сообщений — свои ответы ассистента редактировать нельзя).
static const CGFloat kTimeLabelTopSpacing = 2;
static const CGFloat kTimeLabelHeight = 16;
static const CGFloat kCopyButtonSize = 16;
static const CGFloat kEditButtonSize = 16;
static const CGFloat kIconSpacing = 4;

@interface MAChatMessageCell ()
@property (nonatomic, strong) UIImageView *bubbleView;
@property (nonatomic, strong) MAMarkdownView *markdownView;
@property (nonatomic, strong) MAPhotoBubbleView *photoBubble;
@property (nonatomic, strong) UILabel *timeLabel;
@property (nonatomic, strong) UIButton *messageCopyButton;
@property (nonatomic, strong) UIButton *messageEditButton;
@property (nonatomic, strong) MAMessage *currentMessage;
@property (nonatomic, copy) void (^editHandler)(void);
@end

@implementation MAChatMessageCell

// Текстуры пузырей — глянцевые "капли" с хвостиком (bubbleMine.png хвост
// снизу-справа, bubbleSomeone.png — снизу-слева), не готовые resizable-
// картинки. Insets подобраны так, чтобы скругления и хвостик оставались
// целыми при растяжении, а тянулась только плоская область в середине
// (см. MintAI-skeleton, обсуждение пузырей сообщений).
+ (UIImage *)mineBubbleImage {
	static UIImage *image = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		UIImage *raw = [UIImage imageNamed:@"bubbleMine"];
		image = [raw resizableImageWithCapInsets:UIEdgeInsetsMake(11, 10, 16, 21)
		                             resizingMode:UIImageResizingModeStretch];
	});
	return image;
}

+ (UIImage *)someoneBubbleImage {
	static UIImage *image = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		UIImage *raw = [UIImage imageNamed:@"bubbleSomeone"];
		image = [raw resizableImageWithCapInsets:UIEdgeInsetsMake(11, 17, 16, 14)
		                             resizingMode:UIImageResizingModeStretch];
	});
	return image;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
	self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
	if (self) {
		self.selectionStyle = UITableViewCellSelectionStyleNone;
		self.backgroundColor = [UIColor clearColor];

		_bubbleView = [[UIImageView alloc] init];

		// Фото — отдельный пузырь с хвостиком, обрезанный по его контуру (см. MAPhotoBubbleView).
		_photoBubble = [[MAPhotoBubbleView alloc] init];
		_photoBubble.hidden = YES;

		_bubbleView.userInteractionEnabled = YES;
		_markdownView = [[MAMarkdownView alloc] initWithFrame:CGRectZero];
		_markdownView.backgroundColor = [UIColor clearColor];

		_timeLabel = [[UILabel alloc] init];
		_timeLabel.font = [UIFont systemFontOfSize:11];
		_timeLabel.textColor = [UIColor colorWithWhite:0.6 alpha:1.0];
		_timeLabel.backgroundColor = [UIColor clearColor];

		_messageCopyButton = [UIButton buttonWithType:UIButtonTypeCustom];
		[_messageCopyButton setImage:[UIImage imageNamed:@"iconCopy"] forState:UIControlStateNormal];
		[_messageCopyButton addTarget:self action:@selector(copyButtonTapped) forControlEvents:UIControlEventTouchUpInside];

		_messageEditButton = [UIButton buttonWithType:UIButtonTypeCustom];
		[_messageEditButton setImage:[UIImage imageNamed:@"iconEdit"] forState:UIControlStateNormal];
		[_messageEditButton addTarget:self action:@selector(editButtonTapped) forControlEvents:UIControlEventTouchUpInside];

		[_bubbleView addSubview:_markdownView];
		[self.contentView addSubview:_photoBubble];
		[self.contentView addSubview:_bubbleView];
		[self.contentView addSubview:_timeLabel];
		[self.contentView addSubview:_messageCopyButton];
		[self.contentView addSubview:_messageEditButton];
	}
	return self;
}

+ (UIFont *)messageFont {
	// Явно "Helvetica" (а не systemFontOfSize) — жирный/курсив в разметке
	// (см. MAMarkdownRenderer) собираются из конкретных начертаний этого же
	// семейства ("Helvetica-Bold" и т.п.), и метрики должны совпадать.
	CGFloat size = [MATheme sharedTheme].expressive ? 16 : 15;
	return [UIFont fontWithName:@"Helvetica" size:size] ?: [UIFont systemFontOfSize:size];
}

// "18:00" — время отправки/получения сообщения. NSDateFormatter в SDK 6.1
// уже понимает шаблоны POSIX (setDateFormat:), локальный формат AM/PM тут
// не нужен, поэтому шаблон фиксированный, а не через setTimeStyle:.
+ (NSString *)timeStringForMessage:(MAMessage *)message {
	if (!message.date) return @"";
	static NSDateFormatter *formatter = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		formatter = [[NSDateFormatter alloc] init];
		[formatter setDateFormat:@"HH:mm"];
	});
	return [formatter stringFromDate:message.date];
}

// MAMessage неизменяем. Для замера и показа используем один разбор и одни строки.
+ (MAMarkdownRenderer *)documentForMessage:(MAMessage *)message width:(CGFloat)width {
	if (!message.content.length) return nil;
	static NSMapTable *cache;
	static NSUInteger cachedStyle;
	MATheme *theme = [MATheme sharedTheme];
	NSUInteger style = theme.expressive ? (theme.dark ? 2 : 1) : 0;
	if (!cache || style != cachedStyle) {
		cache = [NSMapTable weakToStrongObjectsMapTable];
		cachedStyle = style;
	}
	MAMarkdownRenderer *document = [cache objectForKey:message];
	// Видимая панель на iPad может всё ещё отрисовывать предыдущую ширину.
	if (!document || ![document matchesWidth:width]) {
		BOOL user = message.role == MAMessageRoleUser;
		UIColor *color = theme.expressive ? (user ? theme.onPrimaryContainerColor : theme.primaryTextColor)
			: (user ? [UIColor whiteColor] : [UIColor blackColor]);
		document = [[MAMarkdownRenderer alloc] initWithMarkdown:message.content
			baseFont:[self messageFont] textColor:color fromUser:user];
		[document sizeForWidth:width];
		[cache setObject:document forKey:message];
	}
	return document;
}

+ (CGSize)textSizeForMessage:(MAMessage *)message maxWidth:(CGFloat)maxWidth {
	MAMarkdownRenderer *document = [self documentForMessage:message width:maxWidth];
	return document ? [document sizeForWidth:maxWidth] : CGSizeZero;
}

+ (CGSize)photoSizeForMessage:(MAMessage *)message width:(CGFloat)width {
	UIImage *image = message.image;
	if (!image || image.size.width <= 0 || image.size.height <= 0) return CGSizeZero;

	CGFloat scale = MAImageSide(width) / MAX(image.size.width, image.size.height);
	scale = MIN(scale, (CGFloat)1.0);
	return CGSizeMake(floorf(image.size.width * scale), floorf(image.size.height * scale));
}

+ (CGFloat)heightForMessage:(MAMessage *)message tableViewWidth:(CGFloat)width {
	CGFloat maxBubbleWidth = MAX(1, floorf(width * kBubbleMaxWidthRatio) - (kBubblePaddingNearTail + kBubblePaddingFarFromTail));
	CGSize textSize = [self textSizeForMessage:message maxWidth:maxBubbleWidth];
	CGSize photoSize = [self photoSizeForMessage:message width:width];

	// Фото и текст — отдельные пузыри друг под другом, как в Сообщениях iOS 6.
	CGFloat bubblesHeight = photoSize.height;
	if (textSize.height > 0 || photoSize.height == 0) {
		CGFloat textBubbleHeight = MAX(textSize.height + kBubblePaddingTop + kBubblePaddingBottom, 32); // не ниже нативной высоты текстуры
		bubblesHeight += (photoSize.height > 0 ? kBubbleGap : 0) + textBubbleHeight;
	}
	return bubblesHeight + kTimeLabelTopSpacing + kTimeLabelHeight + (2 * kBubbleMarginOuter);
}

- (void)configureWithMessage:(MAMessage *)message editHandler:(void (^)(void))editHandler tableViewWidth:(CGFloat)cellWidth {
	BOOL hasText = message.content.length > 0;
	BOOL hasPhoto = (message.image != nil);
	BOOL isUser = (message.role == MAMessageRoleUser);

	self.markdownView.hidden = !hasText;
	MATheme *theme = [MATheme sharedTheme];
	self.bubbleView.image = theme.expressive ? [MAMaterialArtwork bubbleForUser:isUser]
		: (isUser ? [[self class] mineBubbleImage] : [[self class] someoneBubbleImage]);
	self.timeLabel.textColor = theme.expressive ? theme.secondaryTextColor : [UIColor colorWithWhite:0.6 alpha:1];
	[self.photoBubble setNeedsLayout];

	// Текстовый пузырь нужен, если есть текст; пустое сообщение без фото, как и раньше,
	// остаётся пустым пузырём минимального размера.
	BOOL showTextBubble = (hasText || !hasPhoto);
	self.bubbleView.hidden = !showTextBubble;

	self.photoBubble.image = message.image;
	self.photoBubble.tailOnRight = isUser; // хвостик со стороны отправителя
	self.photoBubble.hidden = !hasPhoto;

	// У "моего" пузыря хвостик справа — там нужен больший отступ, у чужого
	// пузыря хвостик слева — отступ зеркалится.
	CGFloat leftPadding = isUser ? kBubblePaddingFarFromTail : kBubblePaddingNearTail;
	CGFloat rightPadding = isUser ? kBubblePaddingNearTail : kBubblePaddingFarFromTail;
	if (theme.expressive) leftPadding = rightPadding = (leftPadding + rightPadding) / 2;

	CGFloat maxBubbleWidth = MAX(1, floorf(cellWidth * kBubbleMaxWidthRatio) - (leftPadding + rightPadding));
	MAMarkdownRenderer *document = [[self class] documentForMessage:message width:maxBubbleWidth];
	CGSize textSize = document ? [document sizeForWidth:maxBubbleWidth] : CGSizeZero;
	CGSize photoSize = [[self class] photoSizeForMessage:message width:cellWidth];

	// Размеры пузырей. Пузырь с фото включает и хвостик (он выступает за край фото).
	CGFloat photoBubbleWidth = photoSize.width + [MAPhotoBubbleView tailWidth];
	// Меньше нативного размера текстуры пузырь быть не должен — иначе
	// cap insets "схлопнутся" и резинка потечёт (см. UIImageResizingMode).
	CGFloat textBubbleWidth = MAX(textSize.width + leftPadding + rightPadding, 43);
	CGFloat textBubbleHeight = MAX(textSize.height + kBubblePaddingTop + kBubblePaddingBottom, 32);

	CGFloat photoBubbleX = isUser ? (cellWidth - photoBubbleWidth - kBubbleMarginOuter) : kBubbleMarginOuter;
	CGFloat textBubbleX = isUser ? (cellWidth - textBubbleWidth - kBubbleMarginOuter) : kBubbleMarginOuter;

	// Раскладываем пузыри сверху вниз: фото, затем текст.
	CGFloat y = kBubbleMarginOuter;
	CGFloat leftEdge = CGFLOAT_MAX;
	CGFloat rightEdge = 0;
	if (hasPhoto) {
		self.photoBubble.frame = CGRectMake(photoBubbleX, y, photoBubbleWidth, photoSize.height);
		leftEdge = MIN(leftEdge, photoBubbleX);
		rightEdge = MAX(rightEdge, photoBubbleX + photoBubbleWidth);
		y += photoSize.height + (showTextBubble ? kBubbleGap : 0);
	}
	if (showTextBubble) {
		self.bubbleView.frame = CGRectMake(textBubbleX, y, textBubbleWidth, textBubbleHeight);
		self.markdownView.frame = CGRectMake(leftPadding, kBubblePaddingTop, textSize.width, textSize.height);
		leftEdge = MIN(leftEdge, textBubbleX);
		rightEdge = MAX(rightEdge, textBubbleX + textBubbleWidth);
		y += textBubbleHeight;
	}

	[self.markdownView displayDocument:document maxWidth:maxBubbleWidth];
	self.currentMessage = message;
	self.editHandler = editHandler;
	BOOL hasCopyableText = (message.content.length > 0);
	// Редактировать можно только свои сообщения — у ответов ассистента
	// иконки карандаша нет вообще (editHandler для них не передаётся).
	BOOL showEditButton = (isUser && editHandler != nil);
	self.messageCopyButton.hidden = !hasCopyableText;
	self.messageEditButton.hidden = !showEditButton;

	CGFloat timeRowY = y + kTimeLabelTopSpacing;
	self.timeLabel.text = [[self class] timeStringForMessage:message];

	if (isUser) {
		// Мои сообщения: у правого края — карандаш, левее — копирование,
		// ещё левее — время; всё прижато к правому краю пузырей (под
		// хвостиком). Каждая иконка есть в раскладке, только если видима.
		CGFloat cursorX = rightEdge;
		if (showEditButton) {
			cursorX -= kEditButtonSize;
			self.messageEditButton.frame = CGRectMake(cursorX, timeRowY, kEditButtonSize, kEditButtonSize);
			cursorX -= kIconSpacing;
		}
		if (hasCopyableText) {
			cursorX -= kCopyButtonSize;
			self.messageCopyButton.frame = CGRectMake(cursorX, timeRowY, kCopyButtonSize, kCopyButtonSize);
			cursorX -= kIconSpacing;
		}
		self.timeLabel.textAlignment = NSTextAlignmentRight;
		self.timeLabel.frame = CGRectMake(cursorX - 44, timeRowY, 44, kTimeLabelHeight);
	} else {
		// Чужие сообщения: копирование у левого края, время — правее (без
		// карандаша — showEditButton здесь всегда NO).
		CGFloat cursorX = leftEdge;
		if (hasCopyableText) {
			self.messageCopyButton.frame = CGRectMake(cursorX, timeRowY, kCopyButtonSize, kCopyButtonSize);
			cursorX += kCopyButtonSize + kIconSpacing;
		}
		self.timeLabel.textAlignment = NSTextAlignmentLeft;
		self.timeLabel.frame = CGRectMake(cursorX, timeRowY, 44, kTimeLabelHeight);
	}
}

#pragma mark - Копирование и редактирование сообщения

- (void)copyButtonTapped {
	if (self.currentMessage.content.length == 0) return;

	[UIPasteboard generalPasteboard].string = self.currentMessage.content;

	// Лёгкая анимация-подтверждение вместо тоста/алерта — коротко гасим и
	// возвращаем иконку, чтобы было понятно, что тап сработал.
	[UIView animateWithDuration:0.1
	                      delay:0
	                    options:UIViewAnimationOptionAllowUserInteraction
	                 animations:^{
		self.messageCopyButton.alpha = 0.2;
	}
	                 completion:^(BOOL finished) {
		[UIView animateWithDuration:0.15 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
			self.messageCopyButton.alpha = 1.0;
		} completion:nil];
	}];
}

- (void)editButtonTapped {
	if (self.editHandler) self.editHandler();
}

@end
