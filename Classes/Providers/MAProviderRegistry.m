#import "MAProviderRegistry.h"
#import "MAOpenAICompatibleProvider.h"
#import "MADeepSeekProvider.h"
#import "MAOpenAIProvider.h"
#import "MAClaudeProvider.h"
#import "MAOpenRouterProvider.h"
#import "MAMistralProvider.h"
#import "MAGeminiProvider.h"
#import "MALocalProvider.h"
#import "MACustomProvider.h"
#import "MAKeychain.h"

static NSString *const kActiveProviderDefaultsKey = @"MAActiveProviderIdentifier";

@implementation MAProviderRegistry

+ (instancetype)sharedRegistry {
	static MAProviderRegistry *shared = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		shared = [[MAProviderRegistry alloc] init];
	});
	return shared;
}

- (instancetype)init {
	self = [super init];
	if (self) {
		_providers = @[
			[[MADeepSeekProvider alloc] init],
			[[MAOpenAIProvider alloc] init],
			[[MAClaudeProvider alloc] init],
			[[MAOpenRouterProvider alloc] init],
			[[MAMistralProvider alloc] init],
			[[MAGeminiProvider alloc] init],
			[[MALocalProvider alloc] init],
			[[MACustomProvider alloc] init],
		];

		_providers = [_providers arrayByAddingObjectsFromArray:[self catalogProviders]];
		for (id<MAProvider> provider in self.providers) {
			[self loadPersistedSettingsIntoProvider:provider];
		}

		NSString *savedIdentifier = [[NSUserDefaults standardUserDefaults] stringForKey:kActiveProviderDefaultsKey];
		id<MAProvider> savedProvider = savedIdentifier ? [self providerWithIdentifier:savedIdentifier] : nil;
		// Если выбранного профиля больше нет, не отправляем беседу другому сервису.
		_activeProvider = savedIdentifier ? savedProvider : (self.providers.count ? self.providers[0] : nil);
	}
	return self;
}

- (NSArray *)catalogProviders {
	NSString *path = [[NSBundle mainBundle] pathForResource:@"Providers" ofType:@"json"];
	NSData *data = path ? [NSData dataWithContentsOfFile:path] : nil;
	NSArray *rows = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
	if (![rows isKindOfClass:[NSArray class]]) return @[];

	NSMutableArray *providers = [NSMutableArray arrayWithCapacity:rows.count];
	for (NSDictionary *row in rows) {
		if (![row isKindOfClass:[NSDictionary class]]) continue;
		NSArray *models = row[@"models"];
		if (![models isKindOfClass:[NSArray class]] || !models.count) continue;
		MAOpenAICompatibleProvider *provider = [[MAOpenAICompatibleProvider alloc]
			initWithIdentifier:[@"models.dev." stringByAppendingString:row[@"id"]]
			displayName:row[@"name"] baseURLString:row[@"url"] model:models[0]];
		provider.catalogModels = models;
		[providers addObject:provider];
	}
	return providers;
}

- (void)setActiveProvider:(id<MAProvider>)activeProvider {
	_activeProvider = activeProvider;
	[[NSUserDefaults standardUserDefaults] setObject:activeProvider.identifier forKey:kActiveProviderDefaultsKey];
	[[NSUserDefaults standardUserDefaults] synchronize];
}

- (id<MAProvider>)providerWithIdentifier:(NSString *)identifier {
	for (id<MAProvider> provider in self.providers) {
		if ([provider.identifier isEqualToString:identifier]) {
			return provider;
		}
	}
	return nil;
}

#pragma mark - Persistence

- (NSString *)apiKeyKeychainKeyForProvider:(id<MAProvider>)provider {
	return [NSString stringWithFormat:@"apiKey.%@", provider.identifier];
}

- (NSString *)baseURLDefaultsKeyForProvider:(id<MAProvider>)provider {
	return [NSString stringWithFormat:@"MABaseURL.%@", provider.identifier];
}

- (NSString *)modelDefaultsKeyForProvider:(id<MAProvider>)provider {
	return [NSString stringWithFormat:@"MAModel.%@", provider.identifier];
}

- (void)loadPersistedSettingsIntoProvider:(id<MAProvider>)provider {
	NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
	NSString *savedBaseURL = [defaults stringForKey:[self baseURLDefaultsKeyForProvider:provider]];
	// При сохранении профиля всегда записывается URL. Пропускаем сотни пустых запросов в Keychain.
	if (!savedBaseURL && [provider.identifier hasPrefix:@"models.dev."]) return;
	NSString *savedKey = [MAKeychain stringForKey:[self apiKeyKeychainKeyForProvider:provider]];
	if (savedKey.length > 0) {
		provider.apiKey = savedKey;
	}

	if (savedBaseURL.length > 0 || (savedBaseURL && [provider.identifier hasPrefix:@"models.dev."])) {
		provider.baseURLString = savedBaseURL;
	}

	NSString *savedModel = [defaults stringForKey:[self modelDefaultsKeyForProvider:provider]];
	if (savedModel.length > 0) {
		provider.model = savedModel;
	}
}

- (void)persistSettingsForProvider:(id<MAProvider>)provider {
	[MAKeychain setString:provider.apiKey forKey:[self apiKeyKeychainKeyForProvider:provider]];

	NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
	[defaults setObject:(provider.baseURLString ?: @"") forKey:[self baseURLDefaultsKeyForProvider:provider]];
	[defaults setObject:(provider.model ?: @"") forKey:[self modelDefaultsKeyForProvider:provider]];
	[defaults synchronize];
}

@end
