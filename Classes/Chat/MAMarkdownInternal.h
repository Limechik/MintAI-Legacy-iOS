#import "MAMarkdownRenderer.h"
#import <CoreText/CoreText.h>
#include "MAMarkdownDialect.h"

#define MA_MD_URL @"MAMarkdownURL"
#define MA_MD_STRIKE @"MAMarkdownStrike"
#define MA_MD_INLINE @"MAMarkdownInlineCode"
#define MA_MD_IMAGE @"MAMarkdownImage"

@interface MAMDText : NSObject
@property(nonatomic, strong) NSMutableAttributedString *value;
@property(nonatomic) MD_ALIGN alignment;
@property(nonatomic) CGRect frame;
@property(nonatomic, strong) NSArray *lines;
- (CGSize)layout:(CGFloat)width;
- (void)drawInContext:(CGContextRef)context clip:(CGRect)clip;
- (NSURL *)urlAtPoint:(CGPoint)point;
@end

@interface MAMDBlock : NSObject
@property(nonatomic) MD_BLOCKTYPE type;
@property(nonatomic) NSUInteger level, depth, quotes, columns;
@property(nonatomic, copy) NSString *language;
@property(nonatomic, copy) NSString *marker;
@property(nonatomic, strong) NSURL *imageURL;
@property(nonatomic, strong) NSMutableArray *cells;
@property(nonatomic) CGRect frame;
@property(nonatomic) CGSize canvasSize;
@property(nonatomic) CGFloat indent;
@end

@interface MAMarkdownRenderer ()
@property(nonatomic, strong) NSMutableArray *blocks;
@property(nonatomic, strong) UIColor *ink, *accent, *panel, *lineColor, *panelInk, *inlineFill;
@property(nonatomic) CGFloat fontSize, measuredWidth;
@property(nonatomic) CGSize measuredSize;
@end
