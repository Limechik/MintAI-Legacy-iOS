#import <UIKit/UIKit.h>

// Parsed once per immutable message. The view and the table use the same layout.
@interface MAMarkdownRenderer : NSObject
- (instancetype)initWithMarkdown:(NSString *)source baseFont:(UIFont *)font
                      textColor:(UIColor *)color fromUser:(BOOL)user;
- (CGSize)sizeForWidth:(CGFloat)width;
- (BOOL)matchesWidth:(CGFloat)width;
@end

@interface MAMarkdownView : UIView
- (void)displayDocument:(MAMarkdownRenderer *)document maxWidth:(CGFloat)width;
@end
