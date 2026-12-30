#import <UIKit/UIKit.h>
#import "MAThemedTableViewController.h"

// Диктовка, параметры звонка и независимая озвучка в чате.
@interface MAVoiceSettingsViewController : MAThemedTableViewController

// Название выбранного сервиса или локального тембра для сводки в настройках.
+ (NSString *)summary;

@end
