#import <UIKit/UIKit.h>
#import "MASearchableListController.h"

typedef NS_ENUM(NSInteger, MAProvidersKind) {
	MAProvidersKindChat = 0,
	MAProvidersKindImage = 1, // OpenAI (DALL·E), OpenRouter, Custom
};

// Список провайдеров одного вида (чат или генерация изображений). Галочка — активный
// провайдер; тап открывает MAProviderDetailViewController (Base URL, модель, ключ).
@interface MAProvidersSettingsViewController : MASearchableListController

@property (nonatomic, assign) BOOL quickSelection;

- (instancetype)initWithKind:(MAProvidersKind)kind;

// Имя активного провайдера для сводки на корневом экране настроек.
+ (NSString *)summaryForKind:(MAProvidersKind)kind;

@end
