#import "MAHTTPClient.h"
#import <ImageIO/ImageIO.h>
#import "MAMarkdownInternal.h"
#import "MALocalization.h"
#import "MATheme.h"
#import "MAWindowLayout.h"
#import <QuartzCore/QuartzCore.h>

@interface MAMDLine : NSObject
@property(nonatomic, strong) id line;
@property(nonatomic) CGRect box;
@property(nonatomic) CGFloat baseline;
@end
@implementation MAMDLine
@end

@implementation MAMDText
- (instancetype)init {
	self = [super init];
	if (self) _value = [[NSMutableAttributedString alloc] init];
	return self;
}

// One set of line breaks for measurement, drawing and hit testing, including iOS 6.
- (CGSize)layout:(CGFloat)width {
	if (!self.value.length) {
		self.lines = @[];
		return CGSizeZero;
	}
	NSMutableArray *lines = [NSMutableArray array];
	CTTypesetterRef typesetter = CTTypesetterCreateWithAttributedString((__bridge CFAttributedStringRef)self.value);
	CGFloat height = 0, used = 0;
	CFIndex length = self.value.length;
	for (CFIndex offset = 0; offset < length;) {
		CFIndex count = CTTypesetterSuggestLineBreak(typesetter, offset, width);
		if (count < 1) count = [self.value.string rangeOfComposedCharacterSequenceAtIndex:offset].length;
		CTLineRef line = CTTypesetterCreateLine(typesetter, CFRangeMake(offset, count));
		CGFloat ascent = 0, descent = 0, leading = 0;
		CGFloat w = ceil(CTLineGetTypographicBounds(line, &ascent, &descent, &leading));
		CGFloat h = MAX(1, ceil(ascent + descent + MAX(leading, 2)));
		CGFloat x = self.alignment == MD_ALIGN_RIGHT ? width-w :
			(self.alignment == MD_ALIGN_CENTER ? floor((width-w)/2) : 0);
		MAMDLine *part = [[MAMDLine alloc] init];
		part.line = CFBridgingRelease(line);
		part.box = CGRectMake(MAX(0,x), height, w, h);
		part.baseline = height + ceil(ascent) + 1;
		[lines addObject:part];
		height += h;
		used = MAX(used, w);
		offset += count;
	}
	CFRelease(typesetter);
	self.lines = lines;
	return CGSizeMake(MIN(width,used+1),height);
}

- (NSURL *)urlAtPoint:(CGPoint)point {
	for (MAMDLine *part in self.lines) {
		if (!CGRectContainsPoint(part.box, point)) continue;
		CTLineRef line = (__bridge CTLineRef)part.line;
		CGFloat px = point.x - part.box.origin.x;
		for (id obj in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
			CTRunRef run = (__bridge CTRunRef)obj;
			NSDictionary *attrs = (__bridge NSDictionary *)CTRunGetAttributes(run);
			if (!attrs[MA_MD_URL] || !CTRunGetGlyphCount(run)) continue;
			CGPoint start;
			CTRunGetPositions(run, CFRangeMake(0, 1), &start);
			CGFloat width = CTRunGetTypographicBounds(run, CFRangeMake(0,0), NULL, NULL, NULL);
			if (px >= start.x && px <= start.x+width) return attrs[MA_MD_URL];
		}
	}
	return nil;
}

- (void)drawInContext:(CGContextRef)context clip:(CGRect)clip {
	for (MAMDLine *part in self.lines) {
		if (CGRectGetMinY(part.box) > CGRectGetMaxY(clip)) break;
		if (CGRectGetMaxY(part.box) < CGRectGetMinY(clip)) continue;
		CTLineRef line = (__bridge CTLineRef)part.line;
		CGContextSaveGState(context);
		CGContextTranslateCTM(context, part.box.origin.x, part.baseline);
		CGContextScaleCTM(context, 1, -1);
		CGContextSetTextMatrix(context, CGAffineTransformIdentity);
		for (id obj in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
			CTRunRef run = (__bridge CTRunRef)obj;
			NSDictionary *attrs = (__bridge NSDictionary *)CTRunGetAttributes(run);
			UIColor *fill = attrs[MA_MD_INLINE];
			if ((!fill && !attrs[MA_MD_URL] && !attrs[MA_MD_STRIKE]) || !CTRunGetGlyphCount(run)) continue;
			CGPoint start;
			CTRunGetPositions(run, CFRangeMake(0,1), &start);
			CGFloat a = 0, d = 0;
			CGFloat w = CTRunGetTypographicBounds(run, CFRangeMake(0,0), &a, &d, NULL);
			if (fill) {
				CGContextSetFillColorWithColor(context, fill.CGColor);
				CGContextFillRect(context, CGRectMake(start.x, -d, w, a+d));
			}
			CGColorRef ink = (__bridge CGColorRef)attrs[(__bridge NSString *)kCTForegroundColorAttributeName];
			if (ink) CGContextSetFillColorWithColor(context, ink);
			if (attrs[MA_MD_URL]) CGContextFillRect(context, CGRectMake(start.x,-2.5,w,1));
			if (attrs[MA_MD_STRIKE]) CGContextFillRect(context, CGRectMake(start.x,floor(a*.35),w,1));
		}
		CGContextSetTextPosition(context, 0, 0);
		CTLineDraw(line, context);
		CGContextRestoreGState(context);
	}
}
@end

@interface MAMDPreview : UIControl
@property(nonatomic, strong) MAMDBlock *block;
@property(nonatomic, strong) UILabel *label;
@property(nonatomic, strong) UIImageView *picture;
@property(nonatomic, strong) id<MACancellableRequest> request;
- (void)load;
@end

// Show the destination before leaving MintAI. Addresses never open automatically.
@interface MAMDLinkSheet : UIActionSheet <UIActionSheetDelegate>
@property(nonatomic, strong) NSURL *destination;
@property(nonatomic, weak) MAMDPreview *preview;
@end

@implementation MAMDLinkSheet
+ (void)showURL:(NSURL *)link anchor:(UIView *)anchor preview:(MAMDPreview *)preview {
	MAMDLinkSheet *sheet = [[self alloc] initWithTitle:link.absoluteString
		delegate:nil cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil];
	sheet.destination = link;
	sheet.delegate = sheet;
	sheet.preview = preview;
	[sheet addButtonWithTitle:MALocalizedString(@"Открыть")];
	[sheet addButtonWithTitle:MALocalizedString(@"Копировать ссылку")];
	if (preview && !preview.picture.image && !preview.request)
		[sheet addButtonWithTitle:MALocalizedString(@"Загрузить изображение")];
	sheet.cancelButtonIndex = [sheet addButtonWithTitle:MALocalizedString(@"Отмена")];
	[[MATheme sharedTheme] styleActionSheet:sheet];
	UIView *host = anchor.window.rootViewController.view ?: anchor.window ?: anchor;
	MAShowSheet(sheet, host, anchor);
}

- (void)actionSheet:(UIActionSheet *)sheet didDismissWithButtonIndex:(NSInteger)index {
	if (index == sheet.cancelButtonIndex) return;
	if (index == 0) [[UIApplication sharedApplication] openURL:self.destination];
	if (index == 1) [UIPasteboard generalPasteboard].string = self.destination.absoluteString;
	if (index == 2) [self.preview load];
}
@end

static UIImage *MAReadThumbnail(NSData *data) {
	CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
	if (!source) return nil;
	NSDictionary *info = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
	double w = [info[(__bridge NSString *)kCGImagePropertyPixelWidth] doubleValue];
	double h = [info[(__bridge NSString *)kCGImagePropertyPixelHeight] doubleValue];
	UIImage *result = nil;
	if (w > 0 && h > 0 && w*h <= 20000000 && MAX(w,h) <= 16384) {
		NSDictionary *options = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @(YES),
			(__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @768,
			(__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @(YES)};
		CGImageRef thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
		if (thumb) {
			result = [UIImage imageWithCGImage:thumb];
			CGImageRelease(thumb);
		}
	}
	CFRelease(source);
	return result;
}

@implementation MAMDPreview
+ (NSCache *)thumbnails {
	static NSCache *cache;
	if (!cache) {
		cache = [[NSCache alloc] init];
		cache.countLimit = 12;
		cache.totalCostLimit = 6*1024*1024;
	}
	return cache;
}

- (instancetype)initWithBlock:(MAMDBlock *)block document:(MAMarkdownRenderer *)document {
	self = [super initWithFrame:block.frame];
	if (!self) return nil;
	_block = block;
	self.backgroundColor = document.panel;
	self.layer.cornerRadius = [MATheme sharedTheme].expressive ? 12 : 6;
	self.clipsToBounds = YES;
	_picture = [[UIImageView alloc] initWithFrame:self.bounds];
	_picture.contentMode = UIViewContentModeScaleAspectFit;
	_picture.image = [[[self class] thumbnails] objectForKey:block.imageURL];
	[self addSubview:_picture];
	_label = [[UILabel alloc] initWithFrame:CGRectInset(self.bounds,6,4)];
	_label.textAlignment = NSTextAlignmentCenter;
	_label.numberOfLines = 4;
	_label.font = [UIFont systemFontOfSize:14];
	_label.textColor = document.panelInk;
	_label.backgroundColor = [UIColor clearColor];
	_label.hidden = _picture.image != nil;
	MAMDText *alt = block.cells[0];
	_label.text = [NSString stringWithFormat:@"%@\n%@", block.imageURL.host, alt.value.string];
	self.accessibilityLabel = _label.text;
	self.accessibilityTraits = UIAccessibilityTraitButton | UIAccessibilityTraitImage;
	[self addSubview:_label];
	[self addTarget:self action:@selector(showActions) forControlEvents:UIControlEventTouchUpInside];
	return self;
}

- (void)showActions {
	[MAMDLinkSheet showURL:self.block.imageURL anchor:self preview:self];
}

- (void)load {
	if (self.request || self.picture.image) return;
	self.label.text = @"…";
	__weak MAMDPreview *weak = self;
	self.request = [MAHTTPClient loadPreview:self.block.imageURL completion:^(NSURLResponse *response, NSData *data, NSError *error) {
		if (!weak) return;
		if (error || !data.length || ![response isKindOfClass:[NSHTTPURLResponse class]] ||
			[(NSHTTPURLResponse *)response statusCode] != 200) {
			weak.request = nil;
			weak.label.text = MALocalizedString(@"Не удалось скачать изображение");
			return;
		}
		dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0), ^{
			UIImage *image = MAReadThumbnail(data);
			dispatch_async(dispatch_get_main_queue(), ^{
				MAMDPreview *view = weak;
				if (!view) return;
				view.request = nil;
				if (!image) {
					view.label.text = MALocalizedString(@"Не удалось декодировать изображение");
					return;
				}
				[[MAMDPreview thumbnails] setObject:image forKey:view.block.imageURL
					cost:CGImageGetBytesPerRow(image.CGImage)*CGImageGetHeight(image.CGImage)];
				view.picture.image = image;
				view.label.hidden = YES;
			});
		});
	}];
}

- (void)dealloc {
	[_request cancel];
}
@end

@interface MAMDCanvas : UIView <UIGestureRecognizerDelegate>
@property(nonatomic, strong) MAMDBlock *block;
@property(nonatomic, strong) MAMarkdownRenderer *document;
@end

static CGPoint MATextOrigin(MAMDBlock *block, MAMDText *text) {
	if (block.type == MD_BLOCK_CODE) return CGPointMake(10,8);
	if (block.type == MD_BLOCK_TABLE) return CGPointMake(text.frame.origin.x+10, text.frame.origin.y+7);
	return CGPointZero;
}

@implementation MAMDCanvas
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
	return [other isKindOfClass:[UITapGestureRecognizer class]];
}

- (void)drawRect:(CGRect)rect {
	MAMDBlock *block = self.block;
	CGContextRef context = UIGraphicsGetCurrentContext();
	NSUInteger index = 0;
	for (MAMDText *text in block.cells) {
		if (block.type == MD_BLOCK_TABLE) {
			NSUInteger row = index++ / block.columns;
			if (!CGRectIntersectsRect(rect,text.frame)) continue;
			if (row == 0 || !(row % 2)) {
				[[self.document.panelInk colorWithAlphaComponent:row ? .035 : .09] setFill];
				UIRectFill(text.frame);
			}
			[self.document.lineColor setStroke];
			CGContextStrokeRectWithWidth(context, text.frame, .5);
		}
		CGPoint origin = MATextOrigin(block, text);
		CGContextSaveGState(context);
		CGContextTranslateCTM(context, origin.x, origin.y);
		[text drawInContext:context clip:CGRectOffset(rect,-origin.x,-origin.y)];
		CGContextRestoreGState(context);
	}
}

- (void)tapped:(UITapGestureRecognizer *)gesture {
	CGPoint p = [gesture locationInView:self];
	for (MAMDText *text in self.block.cells) {
		if (self.block.type == MD_BLOCK_TABLE && !CGRectContainsPoint(text.frame,p)) continue;
		CGPoint origin = MATextOrigin(self.block, text);
		NSURL *link = [text urlAtPoint:CGPointMake(p.x-origin.x,p.y-origin.y)];
		if (!link) continue;
		[MAMDLinkSheet showURL:link anchor:self preview:nil];
		break;
	}
}
@end

// Keep the backing store bounded for long answers and very wide tables.
@interface MAMDTiledCanvas : MAMDCanvas
@end
@implementation MAMDTiledCanvas
+ (Class)layerClass { return [CATiledLayer class]; }
@end

@interface MAMDCodeButton : UIButton
@property(nonatomic, copy) NSString *code;
@end

@implementation MAMDCodeButton
- (void)copyCode {
	[UIPasteboard generalPasteboard].string = self.code;
	[self setTitle:MALocalizedString(@"Скопировано") forState:UIControlStateNormal];
	[NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(restoreTitle) object:nil];
	[self performSelector:@selector(restoreTitle) withObject:nil afterDelay:1.3];
}
- (void)restoreTitle {
	[self setTitle:MALocalizedString(@"Копировать") forState:UIControlStateNormal];
}
@end

@implementation MAMarkdownView
- (void)addCodeHeader:(MAMDBlock *)block to:(UIView *)panel document:(MAMarkdownRenderer *)document {
	CGFloat width = panel.bounds.size.width;
	CGFloat actionWidth = MIN(110, floor(width*.63));
	UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(10,0,MAX(0,width-actionWidth-10),36)];
	label.backgroundColor = [UIColor clearColor];
	label.font = [UIFont boldSystemFontOfSize:12];
	label.textColor = document.panelInk;
	label.text = block.language.length ? block.language : MALocalizedString(@"Код");
	[panel addSubview:label];
	MAMDCodeButton *copy = [[MAMDCodeButton alloc] initWithFrame:CGRectMake(width-actionWidth,0,actionWidth,36)];
	copy.code = ((MAMDText *)block.cells[0]).value.string;
	copy.titleLabel.font = [UIFont boldSystemFontOfSize:13];
	copy.titleLabel.adjustsFontSizeToFitWidth = YES;
	copy.titleLabel.minimumScaleFactor = .65;
	[copy setTitleColor:document.panelInk forState:UIControlStateNormal];
	[copy setTitleColor:[document.panelInk colorWithAlphaComponent:.5] forState:UIControlStateHighlighted];
	[copy restoreTitle];
	[copy addTarget:copy action:@selector(copyCode) forControlEvents:UIControlEventTouchUpInside];
	[panel addSubview:copy];
	UIView *line = [[UIView alloc] initWithFrame:CGRectMake(0,35,width,1)];
	line.backgroundColor = document.lineColor;
	[panel addSubview:line];
}

- (void)displayDocument:(MAMarkdownRenderer *)document maxWidth:(CGFloat)width {
	for (UIView *view in self.subviews) [view removeFromSuperview];
	if (!document) return;
	CGSize size = [document sizeForWidth:width];
	for (MAMDBlock *block in document.blocks) {
		CGRect frame = block.frame;
		for (NSUInteger i = 0; i < MIN(4,block.quotes); ++i) {
			UIView *stripe = [[UIView alloc] initWithFrame:CGRectMake(i*8, frame.origin.y, 3, frame.size.height)];
			stripe.layer.cornerRadius = 1.5;
			stripe.backgroundColor = [document.accent colorWithAlphaComponent:.65];
			[self addSubview:stripe];
		}
		if (block.marker.length) {
			CGFloat markerWidth = MIN(block.indent, MAX(19,block.marker.length*9));
			UILabel *marker = [[UILabel alloc] initWithFrame:CGRectMake(block.indent-markerWidth,frame.origin.y,markerWidth-2,20)];
			marker.font = [UIFont boldSystemFontOfSize:document.fontSize-1];
			marker.textAlignment = NSTextAlignmentCenter;
			marker.adjustsFontSizeToFitWidth = YES;
			marker.minimumScaleFactor = .55;
			marker.textColor = document.accent;
			marker.backgroundColor = [UIColor clearColor];
			marker.text = block.marker;
			[self addSubview:marker];
		}
		if (block.imageURL) {
			[self addSubview:[[MAMDPreview alloc] initWithBlock:block document:document]];
			continue;
		}
		if (block.type == MD_BLOCK_HR) {
			UIView *rule = [[UIView alloc] initWithFrame:CGRectMake(block.indent,frame.origin.y+5,size.width-block.indent,1)];
			rule.backgroundColor = [document.ink colorWithAlphaComponent:.32];
			[self addSubview:rule];
			continue;
		}
		BOOL code = block.type == MD_BLOCK_CODE;
		BOOL panel = code || block.type == MD_BLOCK_TABLE;
		UIView *parent = self;
		CGRect canvasFrame = frame;
		if (panel) {
			UIView *back = [[UIView alloc] initWithFrame:frame];
			back.backgroundColor = document.panel;
			back.layer.cornerRadius = [MATheme sharedTheme].expressive ? 12 : 6;
			back.layer.borderColor = document.lineColor.CGColor;
			back.layer.borderWidth = 1.0 / [UIScreen mainScreen].scale;
			back.clipsToBounds = YES;
			[self addSubview:back];
			CGFloat top = code ? 36 : 0;
			if (code) [self addCodeHeader:block to:back document:document];
			UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0,top,frame.size.width,frame.size.height-top)];
			scroll.contentSize = block.canvasSize;
			scroll.showsVerticalScrollIndicator = NO;
			scroll.directionalLockEnabled = YES;
			scroll.scrollsToTop = NO;
			scroll.scrollEnabled = block.canvasSize.width > frame.size.width;
			[back addSubview:scroll];
			parent = scroll;
			canvasFrame = (CGRect){CGPointZero,block.canvasSize};
		}
		if (CGRectIsEmpty(canvasFrame)) continue;
		BOOL large = MAX(canvasFrame.size.width,canvasFrame.size.height) > 1024;
		Class canvasClass = large ? [MAMDTiledCanvas class] : [MAMDCanvas class];
		MAMDCanvas *canvas = [[canvasClass alloc] initWithFrame:canvasFrame];
		canvas.backgroundColor = [UIColor clearColor];
		canvas.opaque = NO;
		canvas.block = block;
		canvas.document = document;
		canvas.isAccessibilityElement = YES;
		canvas.accessibilityTraits = block.level ? UIAccessibilityTraitHeader : UIAccessibilityTraitStaticText;
		NSMutableString *spoken = [NSMutableString string];
		BOOL links = NO;
		NSUInteger index = 0;
		for (MAMDText *text in block.cells) {
			if (index) [spoken appendString:block.columns && index % block.columns == 0 ? @"\n" : @", "];
			[spoken appendString:text.value.string];
			for (NSUInteger p = 0; !links && p < text.value.length;) {
				NSRange range;
				links = [text.value attribute:MA_MD_URL atIndex:p effectiveRange:&range] != nil;
				p = NSMaxRange(range);
			}
			++index;
		}
		canvas.accessibilityLabel = spoken;
		if (links) {
			UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:canvas action:@selector(tapped:)];
			tap.delegate = canvas;
			[canvas addGestureRecognizer:tap];
		}
		[parent addSubview:canvas];
	}
}
@end
