// Standalone Foundation test. No network requests or system credentials.
// macOS: clang -fobjc-arc -fblocks -framework Foundation -I../Classes/Providers -I../Classes/App tts_test.m -o tts_test && ./tts_test
#import <Foundation/Foundation.h>
#import "MAKeychain.h"
#import "MALocalization.h"
#include <assert.h>

static NSMutableDictionary *secrets, *settings;
NSString *MALocalizedString(NSString *key) { return key; }
@implementation MAKeychain
+ (void)setString:(NSString *)value forKey:(NSString *)key { [secrets setObject:value forKey:key]; }
+ (NSString *)stringForKey:(NSString *)key { return [secrets objectForKey:key]; }
+ (void)deleteKey:(NSString *)key { [secrets removeObjectForKey:key]; }
+ (void)encryptLegacyItems {}
@end

@interface MATestDefaults : NSObject
@end
@implementation MATestDefaults
+ (instancetype)standardUserDefaults {
	static MATestDefaults *defaults;
	if (!defaults) defaults = [MATestDefaults new];
	return defaults;
}
- (void)registerDefaults:(NSDictionary *)defaults { [settings addEntriesFromDictionary:defaults]; }
- (void)setInteger:(NSInteger)n forKey:(NSString *)key { [settings setObject:@(n) forKey:key]; }
- (NSInteger)integerForKey:(NSString *)key { return [[settings objectForKey:key] integerValue]; }
- (void)setObject:(id)value forKey:(NSString *)key { [settings setObject:value forKey:key]; }
- (NSString *)stringForKey:(NSString *)key { return [settings objectForKey:key]; }
@end

#define NSUserDefaults MATestDefaults
#import "../Classes/Voice/MACallOptions.m"
#undef NSUserDefaults

static void checkRequest(MASpeechOptions *o, NSString *key) {
	NSString *text = @"Привет! Test 123.";
	NSURLRequest *r = [o requestForText:text];
	if (o.voice == MATTSVox) {
		assert(!r);
		return;
	}
	assert([r.HTTPMethod isEqual:@"POST"] && !r.HTTPShouldHandleCookies);
	assert([[r valueForHTTPHeaderField:@"Accept"] isEqual:@"audio/mpeg"]);
	NSDictionary *json = [NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];
	assert([[json objectForKey:@"text"] isEqual:text]);
	if (o.voice == MATTSFish) {
		assert([r.URL.absoluteString isEqual:@"https://api.fish.audio/v1/tts"]);
		assert([[r valueForHTTPHeaderField:@"Authorization"] isEqual:[@"Bearer " stringByAppendingString:key]]);
		assert(![r valueForHTTPHeaderField:@"xi-api-key"]);
		assert([[r valueForHTTPHeaderField:@"model"] isEqual:o.model]);
		assert([[json objectForKey:@"reference_id"] isEqual:o.voiceID]);
		assert([[json objectForKey:@"format"] isEqual:@"mp3"]);
	} else {
		assert([r.URL.host isEqual:@"api.elevenlabs.io"]);
		assert([r.URL.path isEqual:[@"/v1/text-to-speech/" stringByAppendingString:o.voiceID]]);
		assert([r.URL.query isEqual:@"output_format=mp3_44100_128"]);
		assert([[r valueForHTTPHeaderField:@"xi-api-key"] isEqual:key]);
		assert(![r valueForHTTPHeaderField:@"Authorization"]);
		assert([[json objectForKey:@"model_id"] isEqual:o.model]);
	}
	assert(![[json allValues] containsObject:key]);
}

int main(void) {
	@autoreleasepool {
		secrets = [NSMutableDictionary dictionary];
		settings = [NSMutableDictionary dictionary];
		[settings setObject:@2 forKey:@"MACallVoice"];
		[secrets setObject:@"call-test" forKey:@"MACall.2.apiKey"];
		MACallOptions *call = [MACallOptions shared];
		MASpeechOptions *chat = [MASpeechOptions chat];
		assert(chat.voice == MATTSVox && call.voice == MATTSEleven);
		checkRequest(call, @"call-test");
		for (NSInteger i=1; i<=2; ++i) {
			chat.voice = i;
			assert(!chat.apiKey && ![chat requestForText:@"test"]);
			chat.apiKey = @"chat-test";
			checkRequest(chat, @"chat-test");
			chat.voiceID = @"bad/path";
			assert(![chat requestForText:@"test"]);
			chat.voiceID = i == 1 ? @"chat-fish" : @"chat-eleven";
			chat.model = @"bad model";
			assert(![chat requestForText:@"test"]);
			chat.model = i == 1 ? @"s3-pro" : @"eleven_multilingual_v2";
			assert(![chat requestForText:@""]);
			assert(![[settings allValues] containsObject:@"chat-test"]);
		}
		for (NSInteger c=0; c<=2; ++c) {
			call.voice = c;
			if (c == 1) call.apiKey = @"call-test";
			for (NSInteger m=0; m<=2; ++m) {
				chat.voice = m;
				assert(call.voice == c);
				if (m) assert([chat.voiceID isEqual:(m == 1 ? @"chat-fish" : @"chat-eleven")]);
				checkRequest(chat, @"chat-test");
				checkRequest(call, @"call-test");
			}
		}
		puts("TTS: 9 chat/call combinations, legacy settings, validation and request bodies OK");
	}
	return 0;
}
