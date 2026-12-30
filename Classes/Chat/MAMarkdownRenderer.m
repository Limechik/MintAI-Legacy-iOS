#import "MAMarkdownInternal.h"
#import "MATheme.h"
#import "MALocalization.h"
#include "entity.h"

@implementation MAMDBlock
- (instancetype)init {
	self = [super init];
	if (self) _cells = [NSMutableArray array];
	return self;
}
@end

static NSString *MAUTF8(const char *text, MD_SIZE size) {
	if (!size || !text) return @"";
	return [[NSString alloc] initWithBytes:text length:size encoding:NSUTF8StringEncoding] ?: @"\uFFFD";
}

static NSString *MAEntity(const char *text, MD_SIZE length) {
	unsigned scalars[2] = {0, 0};
	if (length >= 4 && text[1] == '#') {
		BOOL hex = text[2] == 'x' || text[2] == 'X';
		for (unsigned i = hex ? 3 : 2; i < length-1; i++) {
			unsigned c = text[i];
			scalars[0] = scalars[0] * (hex ? 16 : 10) + (c <= '9' ? c-'0' : (c | 32)-'a'+10);
			if (scalars[0] > 0x10FFFF) break;
		}
	} else {
		const ENTITY *e = entity_lookup(text, length);
		if (!e) return MAUTF8(text, length);
		scalars[0] = e->codepoints[0];
		scalars[1] = e->codepoints[1];
	}
	unichar out[4];
	unsigned n = 0;
	for (unsigned i = 0; i < 2; ++i) {
		unsigned c = scalars[i];
		if (i && !c) break;
		if (!c || c > 0x10FFFF || (c >= 0xD800 && c <= 0xDFFF)) c = 0xFFFD;
		if (c <= 0xFFFF) out[n++] = c;
		else {
			c -= 0x10000;
			out[n++] = 0xD800 + (c >> 10);
			out[n++] = 0xDC00 + (c & 1023);
		}
	}
	return [NSString stringWithCharacters:out length:n];
}

static NSString *MAAttribute(MD_ATTRIBUTE a) {
	if (!a.size) return @"";
	if (!a.substr_types) return MAUTF8(a.text, a.size);
	NSMutableString *s = [NSMutableString string];
	for (unsigned i = 0; a.substr_offsets[i] < a.size; ++i) {
		MD_OFFSET offset = a.substr_offsets[i];
		MD_SIZE length = a.substr_offsets[i+1] - offset;
		[s appendString:a.substr_types[i] == MD_TEXT_ENTITY ? MAEntity(a.text+offset, length)
			: MAUTF8(a.text+offset, length)];
	}
	return s;
}

// Remote resources are never fetched while measuring or displaying a conversation.
static NSURL *MAExternalURL(NSString *string) {
	if (!string.length || string.length > 8192 ||
		[string rangeOfCharacterFromSet:[NSCharacterSet controlCharacterSet]].location != NSNotFound) return nil;
	NSURL *url = [NSURL URLWithString:string];
	if (!url) url = [NSURL URLWithString:[string stringByAddingPercentEscapesUsingEncoding:NSUTF8StringEncoding]];
	NSString *scheme = url.scheme.lowercaseString;
	if ([scheme isEqualToString:@"mailto"] && url.resourceSpecifier.length) return url;
	if (![scheme isEqualToString:@"https"] && ![scheme isEqualToString:@"http"]) return nil;
	return url.host.length && !url.user && !url.password ? url : nil;
}

@interface MAMDBuilder : NSObject {
	MAMarkdownRenderer *_document;
	MAMDBlock *_block;
	MAMDText *_text;
	NSMutableArray *_lists, *_links;
	NSMutableDictionary *_fonts;
	NSString *_marker;
	NSUInteger _quotes, _bold, _italic, _strike, _mono, _images;
	NSUInteger _linkStart;
	BOOL _headerCell;
}
- (instancetype)initWithDocument:(MAMarkdownRenderer *)document;
- (void)enter:(MD_BLOCKTYPE)type detail:(void *)detail;
- (void)leave:(MD_BLOCKTYPE)type;
- (void)span:(MD_SPANTYPE)type opening:(BOOL)opening detail:(void *)detail;
- (void)append:(NSString *)value;
@end

@implementation MAMDBuilder
- (instancetype)initWithDocument:(MAMarkdownRenderer *)document {
	self = [super init];
	if (self) {
		_document = document;
		_lists = [NSMutableArray array];
		_links = [NSMutableArray array];
		_fonts = [NSMutableDictionary dictionary];
	}
	return self;
}

- (void)start:(MD_BLOCKTYPE)type {
	_block = [[MAMDBlock alloc] init];
	_block.type = type;
	_block.quotes = _quotes;
	_block.depth = _lists.count;
	_block.marker = _marker;
	_marker = nil;
	[_document.blocks addObject:_block];
	_text = nil;
	if (type != MD_BLOCK_TABLE && type != MD_BLOCK_HR) {
		_text = [[MAMDText alloc] init];
		[_block.cells addObject:_text];
	}
}

- (void)finish {
	if (_block.type == MD_BLOCK_CODE && [_text.value.string hasSuffix:@"\n"])
		[_text.value deleteCharactersInRange:NSMakeRange(_text.value.length-1, 1)];
	_text = nil;
	_block = nil;
}

- (void)enter:(MD_BLOCKTYPE)type detail:(void *)detail {
	switch (type) {
		case MD_BLOCK_QUOTE: [self finish]; ++_quotes; break;
		case MD_BLOCK_UL:
		case MD_BLOCK_OL: {
			if (_marker) [self start:MD_BLOCK_P];
			[self finish];
			[_lists addObject:type == MD_BLOCK_UL ? [NSNull null] : @(((MD_BLOCK_OL_DETAIL *)detail)->start)];
			break;
		}
		case MD_BLOCK_LI: {
			[self finish];
			MD_BLOCK_LI_DETAIL *item = detail;
			id number = _lists.lastObject;
			if (number == [NSNull null]) _marker = _lists.count % 2 ? @"•" : @"◦";
			else {
				_marker = [NSString stringWithFormat:@"%@.", number];
				_lists[_lists.count-1] = @([number unsignedLongLongValue]+1);
			}
			if (item->is_task) _marker = item->task_mark == ' ' ? @"☐" : @"☑";
			break;
		}
		case MD_BLOCK_H:
			[self start:type];
			_block.level = ((MD_BLOCK_H_DETAIL *)detail)->level;
			break;
		case MD_BLOCK_CODE:
			[self start:type];
			_block.language = MAAttribute(((MD_BLOCK_CODE_DETAIL *)detail)->lang);
			break;
		case MD_BLOCK_TABLE:
			[self start:type];
			_block.columns = ((MD_BLOCK_TABLE_DETAIL *)detail)->col_count;
			break;
		case MD_BLOCK_TD:
		case MD_BLOCK_TH:
			_headerCell = type == MD_BLOCK_TH;
			_text = [[MAMDText alloc] init];
			_text.alignment = ((MD_BLOCK_TD_DETAIL *)detail)->align;
			[_block.cells addObject:_text];
			break;
		case MD_BLOCK_P: case MD_BLOCK_HR: case MD_BLOCK_HTML: [self start:type]; break;
		default: break;
	}
}

- (void)leave:(MD_BLOCKTYPE)type {
	switch (type) {
		case MD_BLOCK_TH: case MD_BLOCK_TD:
			_headerCell = NO;
			_text = nil;
			return;
		case MD_BLOCK_TR: case MD_BLOCK_THEAD: case MD_BLOCK_TBODY: return;
		case MD_BLOCK_QUOTE: --_quotes; break;
		case MD_BLOCK_UL: case MD_BLOCK_OL: [_lists removeLastObject]; break;
		case MD_BLOCK_LI:
			if (_marker) [self start:MD_BLOCK_P];
			break;
		default: break;
	}
	[self finish];
}

- (void)span:(MD_SPANTYPE)type opening:(BOOL)opening detail:(void *)detail {
	switch (type) {
		case MD_SPAN_EM: opening ? ++_italic : --_italic; break;
		case MD_SPAN_STRONG: opening ? ++_bold : --_bold; break;
		case MD_SPAN_DEL: opening ? ++_strike : --_strike; break;
		case MD_SPAN_CODE: opening ? ++_mono : --_mono; break;
		case MD_SPAN_A: case MD_SPAN_IMG: {
			BOOL image = type == MD_SPAN_IMG;
			if (!opening) {
				if (!image && _text.value.length == _linkStart && [_links.lastObject isKindOfClass:[NSURL class]])
					[self append:[_links.lastObject absoluteString]];
				if (image) --_images;
				[_links removeLastObject];
				break;
			}
			if (image) ++_images;
			else _linkStart = _text.value.length;
			MD_ATTRIBUTE attr = image ? ((MD_SPAN_IMG_DETAIL *)detail)->src : ((MD_SPAN_A_DETAIL *)detail)->href;
			NSURL *url = MAExternalURL(MAAttribute(attr));
			[_links addObject:url ?: (id)[NSNull null]];
			if (image) [self append:[MALocalizedString(@"Изображение") stringByAppendingString:@" ↗ "]];
			break;
		}
		default: break;
	}
}

- (id)font {
	BOOL code = _mono || _block.type == MD_BLOCK_CODE;
	BOOL bold = _bold || _block.level || _headerCell;
	CGFloat size = _document.fontSize;
	if (_block.level) {
		static const int delta[] = {0, 9, 6, 4, 2, 1, 0};
		size += delta[MIN(6, _block.level)];
	}
	if (_block.type == MD_BLOCK_TABLE) size -= 1;
	if (code) size -= 1;
	NSString *name = code ? (bold ? @"Courier-Bold" : @"Courier") :
		bold ? (_italic ? @"Helvetica-BoldOblique" : @"Helvetica-Bold") :
		(_italic ? @"Helvetica-Oblique" : @"Helvetica");
	NSString *key = [NSString stringWithFormat:@"%@%d", name, (int)size];
	id font = _fonts[key];
	if (!font) {
		font = CFBridgingRelease(CTFontCreateWithName((__bridge CFStringRef)name, size, NULL));
		_fonts[key] = font;
	}
	return font;
}

- (void)append:(NSString *)value {
	if (!value.length) return;
	if (!_block) [self start:MD_BLOCK_P]; // Tight list items have no paragraph event.
	if (!_text) return;
	BOOL panel = _block.type == MD_BLOCK_CODE || _block.type == MD_BLOCK_TABLE;
	UIColor *color = panel ? _document.panelInk : _document.ink;
	NSMutableDictionary *attrs = [NSMutableDictionary dictionary];
	attrs[(__bridge NSString *)kCTFontAttributeName] = [self font];
	if (_strike) attrs[MA_MD_STRIKE] = @(YES);
	if (_mono) attrs[MA_MD_INLINE] = _document.inlineFill;
	id link = _links.lastObject;
	if ([link isKindOfClass:[NSURL class]]) {
		attrs[MA_MD_URL] = link;
		if (_images) attrs[MA_MD_IMAGE] = link;
		if (!panel) color = _document.accent;
	}
	attrs[(__bridge NSString *)kCTForegroundColorAttributeName] = (__bridge id)color.CGColor;
	[_text.value appendAttributedString:[[NSAttributedString alloc] initWithString:value attributes:attrs]];
}
@end

static int MAEnterBlock(MD_BLOCKTYPE type, void *detail, void *ctx) {
	[(__bridge MAMDBuilder *)ctx enter:type detail:detail];
	return 0;
}
static int MALeaveBlock(MD_BLOCKTYPE type, void *detail, void *ctx) {
	[(__bridge MAMDBuilder *)ctx leave:type];
	return 0;
}
static int MAEnterSpan(MD_SPANTYPE type, void *detail, void *ctx) {
	[(__bridge MAMDBuilder *)ctx span:type opening:YES detail:detail];
	return 0;
}
static int MALeaveSpan(MD_SPANTYPE type, void *detail, void *ctx) {
	[(__bridge MAMDBuilder *)ctx span:type opening:NO detail:detail];
	return 0;
}
static int MAReadText(MD_TEXTTYPE type, const char *text, MD_SIZE size, void *ctx) {
	@autoreleasepool {
		NSString *s;
		switch (type) {
			case MD_TEXT_NULLCHAR: s = @"\uFFFD"; break;
			case MD_TEXT_BR: case MD_TEXT_SOFTBR: s = @"\n"; break;
			case MD_TEXT_ENTITY: s = MAEntity(text, size); break;
			case MD_TEXT_HTML: {
				s = MAUTF8(text, size);
				NSString *tag = [s.lowercaseString stringByReplacingOccurrencesOfString:@" " withString:@""];
				if ([tag isEqualToString:@"<br>"] || [tag isEqualToString:@"<br/>"]) s = @"\n";
				break;
			}
			default: s = MAUTF8(text, size); break;
		}
		[(__bridge MAMDBuilder *)ctx append:s];
	}
	return 0;
}

@implementation MAMarkdownRenderer
- (instancetype)initWithMarkdown:(NSString *)source baseFont:(UIFont *)font
                      textColor:(UIColor *)color fromUser:(BOOL)user {
	self = [super init];
	if (!self) return nil;
	MATheme *theme = [MATheme sharedTheme];
	BOOL dark = theme.expressive && theme.dark;
	_fontSize = font.pointSize;
	_ink = color;
	_accent = theme.expressive ? theme.accentColor :
		(user ? [UIColor whiteColor] : [UIColor colorWithRed:.02 green:.29 blue:.65 alpha:1]);
	_panel = dark ? [UIColor colorWithRed:.055 green:.085 blue:.08 alpha:1] :
		[UIColor colorWithRed:.96 green:.98 blue:.975 alpha:1];
	_panelInk = dark ? theme.primaryTextColor : [UIColor colorWithWhite:.10 alpha:1];
	_lineColor = [_panelInk colorWithAlphaComponent:.23];
	_inlineFill = [color colorWithAlphaComponent:.12];
	_blocks = [NSMutableArray array];
	MAMDBuilder *builder = [[MAMDBuilder alloc] initWithDocument:self];
	MD_PARSER parser = {
		.flags = MA_MD_FLAGS, .enter_block = MAEnterBlock, .leave_block = MALeaveBlock,
		.enter_span = MAEnterSpan, .leave_span = MALeaveSpan, .text = MAReadText
	};
	NSData *bytes = [source dataUsingEncoding:NSUTF8StringEncoding];
	int result = bytes.length && bytes.length <= UINT_MAX
		? md_parse(bytes.bytes, (MD_SIZE)bytes.length, &parser, (__bridge void *)builder) : -1;
	if (result || !_blocks.count) {
		[_blocks removeAllObjects];
		builder = [[MAMDBuilder alloc] initWithDocument:self];
		[builder append:source];
	}
	return self;
}

- (CGSize)measureTable:(MAMDBlock *)block width:(CGFloat)available {
	NSUInteger cols = block.columns;
	if (!cols || block.cells.count < cols) return CGSizeZero;
	NSMutableData *storage = [NSMutableData dataWithLength:cols * sizeof(CGFloat)];
	CGFloat *widths = storage.mutableBytes;
	CGFloat total = 0;
	for (NSUInteger c = 0; c < cols; ++c) {
		CGFloat preferred = 60;
		for (NSUInteger i = c; i < block.cells.count; i += cols) {
			MAMDText *text = block.cells[i];
			if (!text.value.length) continue;
			CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)text.value);
			if (!line) continue;
			preferred = MAX(preferred, ceil(CTLineGetTypographicBounds(line, NULL, NULL, NULL)) + 20);
			CFRelease(line);
			if (preferred >= 210) break;
		}
		widths[c] = MIN(preferred, MIN(210, available));
		total += widths[c];
	}
	if (total < available) {
		CGFloat extra = floor((available-total)/cols);
		for (NSUInteger c = 0; c < cols; ++c) widths[c] += extra;
		widths[cols-1] += available-total-extra*cols;
		total = available;
	}
	CGFloat y = 0;
	for (NSUInteger row = 0; row+cols <= block.cells.count; row += cols) {
		CGFloat x = 0, height = 34;
		for (NSUInteger c = 0; c < cols; ++c) {
			MAMDText *text = block.cells[row+c];
			CGSize size = [text layout:MAX(1,widths[c]-20)];
			height = MAX(height, size.height+14);
		}
		for (NSUInteger c = 0; c < cols; ++c) {
			MAMDText *text = block.cells[row+c];
			text.frame = CGRectMake(x, y, widths[c], height);
			x += widths[c];
		}
		y += height;
	}
	return CGSizeMake(total, y);
}

- (BOOL)matchesWidth:(CGFloat)width {
	return self.measuredWidth == MAX(1, floor(width));
}

- (CGSize)sizeForWidth:(CGFloat)width {
	width = MAX(1, floor(width));
	if (self.measuredWidth == width) return self.measuredSize;
	CGFloat y = 0, used = 0;
	for (MAMDBlock *block in self.blocks) {
		CGFloat indent = MIN(floor(width*.45), block.quotes*11 + block.depth*19 +
		                    MAX(0, (NSInteger)block.marker.length*9-19));
		CGFloat room = width-indent;
		block.indent = indent;
		CGSize size;
		MAMDText *text = block.cells.count ? block.cells[0] : nil;
		if (block.type == MD_BLOCK_TABLE) {
			block.canvasSize = [self measureTable:block width:room];
			size = CGSizeMake(room, block.canvasSize.height);
		} else if (block.type == MD_BLOCK_CODE) {
			CGSize code = [text layout:2048];
			block.canvasSize = CGSizeMake(MAX(room, code.width+20), MAX(20,code.height)+16);
			size = CGSizeMake(room, block.canvasSize.height+36);
		} else if (block.type == MD_BLOCK_HR) {
			size = CGSizeMake(room, 12);
		} else {
			size = [text layout:room];
			if (block.marker.length) size.height = MAX(size.height, 19);
			block.canvasSize = size;
			if (text.value.length) {
				NSRange range;
				NSURL *image = [text.value attribute:MA_MD_IMAGE atIndex:0 longestEffectiveRange:&range
					inRange:NSMakeRange(0, text.value.length)];
				if ([image.scheme.lowercaseString isEqualToString:@"https"] && range.length == text.value.length) {
					block.imageURL = image;
					size = CGSizeMake(room, MIN(220, floor(room*.58)));
				}
			}
		}
		if (y > 0) y += block.level ? 13 : (block.depth ? 5 : 9);
		block.frame = CGRectMake(indent, y, size.width, size.height);
		used = MAX(used, CGRectGetMaxX(block.frame));
		y = CGRectGetMaxY(block.frame);
	}
	self.measuredWidth = width;
	self.measuredSize = CGSizeMake(MIN(width, MAX(1,ceil(used))), MAX(1,ceil(y)));
	return self.measuredSize;
}
@end
