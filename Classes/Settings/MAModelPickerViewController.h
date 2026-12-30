#import <UIKit/UIKit.h>
#import "MASearchableListController.h"

// Список моделей локального сервера или каталога.
// Тап по строке — выбор модели и возврат на экран провайдера.
@interface MAModelPickerViewController : MASearchableListController

- (instancetype)initWithModels:(NSArray *)models
                 selectedModel:(NSString *)selectedModel
                      onSelect:(void (^)(NSString *model))onSelect;

@end
