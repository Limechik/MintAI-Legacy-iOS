#import "MACallOptions.h"
#import "MAKeychain.h"
#import "MALocalization.h"

@implementation MACallOptions

+ (instancetype)shared {
	static MACallOptions *options;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		options = [MACallOptions new];
		[[NSUserDefaults standardUserDefaults] registerDefaults:@{
			@"MACallPause": @1, @"MACallSensitivity": @1
		}];
	});
	return options;
}

- (NSString *)storagePrefix {
	// Сохраняем имена ключей версий до 1.1-8.
	return @"MACall";
}
- (NSInteger)pauseIndex {
	NSInteger i = [[NSUserDefaults standardUserDefaults] integerForKey:@"MACallPause"];
	return i >= 0 && i < 3 ? i : 1;
}
- (void)setPauseIndex:(NSInteger)i {
	[[NSUserDefaults standardUserDefaults] setInteger:i forKey:@"MACallPause"];
}
- (NSTimeInterval)pauseDuration {
	return (double[]){0.65, 1.1, 1.8}[self.pauseIndex];
}
- (NSInteger)sensitivity {
	NSInteger i = [[NSUserDefaults standardUserDefaults] integerForKey:@"MACallSensitivity"];
	return i >= 0 && i < 3 ? i : 1;
}
- (void)setSensitivity:(NSInteger)i {
	[[NSUserDefaults standardUserDefaults] setInteger:i forKey:@"MACallSensitivity"];
}
- (float)threshold {
	// MAVoiceService переводит -55…0 дБ в диапазон 0…1.
	return (float[]){0.49f, 0.32f, 0.19f}[self.sensitivity];
}
@end

@implementation MASpeechOptions

+ (instancetype)chat {
	static MASpeechOptions *options;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ options = [MASpeechOptions new]; });
	return options;
}

- (NSString *)storagePrefix {
	return @"MAChatSpeech";
}
- (MATTSVoice)voice {
	NSString *key = [[self storagePrefix] stringByAppendingString:@"Voice"];
	NSInteger index = [[NSUserDefaults standardUserDefaults] integerForKey:key];
	return index == MATTSFish || index == MATTSEleven ? index : MATTSVox;
}
- (void)setVoice:(MATTSVoice)value {
	NSString *key = [[self storagePrefix] stringByAppendingString:@"Voice"];
	[[NSUserDefaults standardUserDefaults] setInteger:value forKey:key];
}
- (NSString *)voiceName {
	return [@[@"VoxSynth", @"Fish Audio", @"ElevenLabs"] objectAtIndex:self.voice];
}
- (NSString *)key:(NSString *)field {
	return [NSString stringWithFormat:@"%@.%ld.%@", [self storagePrefix], (long)self.voice, field];
}
- (NSString *)apiKey {
	return [MAKeychain stringForKey:[self key:@"apiKey"]];
}
- (void)setApiKey:(NSString *)value {
	[MAKeychain setString:value forKey:[self key:@"apiKey"]];
}
- (NSString *)voiceID {
	NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:[self key:@"voiceID"]];
	if (saved.length) return saved;
	return self.voice == MATTSFish ? @"933563129e564b19a115bedd57b7406a" : @"JBFqnCBsd6RMkjVDRZzb";
}
- (void)setVoiceID:(NSString *)value {
	[[NSUserDefaults standardUserDefaults] setObject:value ?: @"" forKey:[self key:@"voiceID"]];
}
- (NSString *)model {
	NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:[self key:@"model"]];
	if (saved.length) return saved;
	return self.voice == MATTSFish ? @"s3-pro" : @"eleven_multilingual_v2";
}
- (void)setModel:(NSString *)value {
	[[NSUserDefaults standardUserDefaults] setObject:value ?: @"" forKey:[self key:@"model"]];
}
- (NSString *)configurationError {
	if (self.voice == MATTSVox) return nil;
	NSString *key = self.apiKey;
	if (!key.length || [key rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].location != NSNotFound)
		return [NSString stringWithFormat:MALocalizedString(@"Проверьте API-ключ %@ в настройках голоса."), self.voiceName];
	NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:
		@"0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_."] invertedSet];
	if ([self.voiceID rangeOfCharacterFromSet:invalid].location != NSNotFound ||
	    [self.model rangeOfCharacterFromSet:invalid].location != NSNotFound)
		return MALocalizedString(@"Проверьте идентификатор голоса и название модели.");
	return nil;
}
- (NSURLRequest *)requestForText:(NSString *)text {
	if (self.voice == MATTSVox || !text.length || [self configurationError]) return nil;
	BOOL fish = self.voice == MATTSFish;
	NSString *url = fish ? @"https://api.fish.audio/v1/tts" :
		[NSString stringWithFormat:@"https://api.elevenlabs.io/v1/text-to-speech/%@?output_format=mp3_44100_128", self.voiceID];
	NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]
		cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:60];
	request.HTTPMethod = @"POST";
	request.HTTPShouldHandleCookies = NO;
	[request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
	[request setValue:@"audio/mpeg" forHTTPHeaderField:@"Accept"];
	NSMutableDictionary *body = [@{@"text": text} mutableCopy];
	if (fish) {
		[request setValue:[@"Bearer " stringByAppendingString:self.apiKey] forHTTPHeaderField:@"Authorization"];
		[request setValue:self.model forHTTPHeaderField:@"model"];
		[body setObject:self.voiceID forKey:@"reference_id"];
		[body setObject:@"mp3" forKey:@"format"];
	} else {
		[request setValue:self.apiKey forHTTPHeaderField:@"xi-api-key"];
		[body setObject:self.model forKey:@"model_id"];
	}
	request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:NULL];
	return request;
}
@end
