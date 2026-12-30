#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, MAMaterialButton) {
	MAMaterialAdd, MAMaterialMic, MAMaterialStop, MAMaterialSend
};

@interface MAMaterialArtwork : NSObject
+ (UIImage *)button:(MAMaterialButton)button;
+ (UIImage *)rosette;
+ (UIImage *)bubbleForUser:(BOOL)user;
@end
