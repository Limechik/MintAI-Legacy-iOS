#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, MATTSVoice) {
	MATTSVox = 0, MATTSFish, MATTSEleven
};

// Отдельные профили чата и звонка. Ключи хранятся в Keychain по сервису и режиму.
@interface MASpeechOptions : NSObject
+ (instancetype)chat;
@property (nonatomic) MATTSVoice voice;
@property (nonatomic, readonly) NSString *voiceName;
@property (nonatomic, copy) NSString *voiceID;
@property (nonatomic, copy) NSString *model;
@property (nonatomic, copy) NSString *apiKey;
- (NSString *)configurationError;
- (NSURLRequest *)requestForText:(NSString *)text;
@end

@interface MACallOptions : MASpeechOptions
+ (instancetype)shared;
@property (nonatomic) NSInteger pauseIndex;
@property (nonatomic) NSInteger sensitivity;
@property (nonatomic, readonly) NSTimeInterval pauseDuration;
@property (nonatomic, readonly) float threshold;
@end
