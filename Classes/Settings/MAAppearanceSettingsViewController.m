#import "MAAppearanceSettingsViewController.h"
#import "MAWindowLayout.h"
#import "MAWallpaperStore.h"
#import "MALocalization.h"
#import "MATheme.h"

static NSString *const kWallpaperCellIdentifier = @"WallpaperCell";
static NSString *const kThemeSwitchCellIdentifier = @"ThemeSwitchCell";
static const NSInteger kWallpaperSheetTag = 300;

typedef NS_ENUM(NSInteger, MAAppearanceSection) {
	MAAppearanceSectionStyle,
	MAAppearanceSectionTheme,
	MAAppearanceSectionWallpaper,
	MAAppearanceSectionCount,
};

@interface MAAppearanceSettingsViewController () <UIActionSheetDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@end

@implementation MAAppearanceSettingsViewController {
	MAPhotoPresenter *_photoPresenter;
}

- (instancetype)init {
	self = [super initWithStyle:UITableViewStyleGrouped];
	if (self) {
		self.title = MALocalizedString(@"Оформление");
	}
	return self;
}

+ (NSString *)summary {
	if ([MATheme sharedTheme].expressive) return @"M3 Expressive";
	return [MATheme sharedTheme].dark ? MALocalizedString(@"Тёмная") : MALocalizedString(@"Светлая");
}

- (void)viewDidLoad {
	[super viewDidLoad];
	[[NSNotificationCenter defaultCenter] addObserver:self
	                                          selector:@selector(languageDidChange:)
	                                              name:MALanguageDidChangeNotification
	                                            object:nil];
}

- (void)dealloc {
	[[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)languageDidChange:(NSNotification *)notification {
	self.title = MALocalizedString(@"Оформление");
	[self.tableView reloadData];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
	return MAAppearanceSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
	return section == MAAppearanceSectionStyle ? 2 : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
	if (section == MAAppearanceSectionStyle) return MALocalizedString(@"Стиль интерфейса");
	return (section == MAAppearanceSectionTheme) ? MALocalizedString(@"Тема") : MALocalizedString(@"Обои");
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
	if (indexPath.section == MAAppearanceSectionStyle) {
		NSString *key = MAThemedReuseID(@"InterfaceStyle");
		UITableViewCell *choice = [tableView dequeueReusableCellWithIdentifier:key];
		if (!choice) choice = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:key];
		BOOL expressive = indexPath.row == 1;
		BOOL selected = expressive == [MATheme sharedTheme].expressive;
		choice.textLabel.text = expressive ? @"Material 3 Expressive" : MALocalizedString(@"Классический");
		choice.textLabel.adjustsFontSizeToFitWidth = YES;
		choice.accessoryType = selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
		choice.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
		return choice;
	}
	if (indexPath.section == MAAppearanceSectionTheme) {
		UITableViewCell *switchCell = [tableView dequeueReusableCellWithIdentifier:MAThemedReuseID(kThemeSwitchCellIdentifier)];
		if (!switchCell) {
			switchCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
			                                    reuseIdentifier:MAThemedReuseID(kThemeSwitchCellIdentifier)];
			UIControl<MAToggle> *toggle = MANewToggle();
			[toggle addTarget:self action:@selector(darkThemeSwitchChanged:) forControlEvents:UIControlEventValueChanged];
			switchCell.accessoryView = toggle;
			switchCell.selectionStyle = UITableViewCellSelectionStyleNone;
		}
		switchCell.textLabel.text = MALocalizedString(@"Тёмная тема");
		((UIControl<MAToggle> *)switchCell.accessoryView).on = [MATheme sharedTheme].dark;
		return switchCell;
	}

	UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:MAThemedReuseID(kWallpaperCellIdentifier)];
	if (!cell) {
		cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
		                              reuseIdentifier:MAThemedReuseID(kWallpaperCellIdentifier)];
	}

	cell.textLabel.text = MALocalizedString(@"Обои чата");
	UIImage *wallpaper = [[MAWallpaperStore sharedStore] wallpaperImage];
	cell.detailTextLabel.text = wallpaper ? MALocalizedString(@"Своя картинка") : MALocalizedString(@"Стандартный фон");
	cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
	cell.imageView.image = nil;

	if (wallpaper) {
		// Маленький квадратный превью выбранного фона слева от текста.
		CGSize thumbSize = CGSizeMake(30, 30);
		UIGraphicsBeginImageContextWithOptions(thumbSize, YES, 0.0);
		[wallpaper drawInRect:CGRectMake(0, 0, thumbSize.width, thumbSize.height)];
		UIImage *thumbnail = UIGraphicsGetImageFromCurrentImageContext();
		UIGraphicsEndImageContext();
		cell.imageView.image = thumbnail;
	}

	return cell;
}

#pragma mark - Тема

// Переключаем с небольшой задержкой: сама перерисовка таблицы прервала бы
// анимацию тумблера, а так он успевает доехать до конца.
- (void)darkThemeSwitchChanged:(UIControl<MAToggle> *)sender {
	BOOL dark = sender.on;
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		[MATheme sharedTheme].dark = dark;
	});
}

#pragma mark - Обои

- (void)presentWallpaperOptions {
	BOOL hasWallpaper = ([[MAWallpaperStore sharedStore] wallpaperImage] != nil);

	UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:nil
	                                                     delegate:self
	                                            cancelButtonTitle:nil
	                                       destructiveButtonTitle:nil
	                                            otherButtonTitles:nil];
	sheet.tag = kWallpaperSheetTag;
	[[MATheme sharedTheme] styleActionSheet:sheet];

	[sheet addButtonWithTitle:MALocalizedString(@"Выбрать фото из галереи")];
	if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) {
		[sheet addButtonWithTitle:MALocalizedString(@"Сделать фото")];
	}
	if (hasWallpaper) {
		sheet.destructiveButtonIndex = [sheet addButtonWithTitle:MALocalizedString(@"Сбросить на стандартный фон")];
	}
	NSInteger cancelIndex = [sheet addButtonWithTitle:MALocalizedString(@"Отмена")];
	sheet.cancelButtonIndex = cancelIndex;

	MAShowSheet(sheet, self.view, self.sheetAnchor);
}

- (void)presentWallpaperPickerWithSourceType:(UIImagePickerControllerSourceType)sourceType {
	UIImagePickerController *picker = [[UIImagePickerController alloc] init];
	picker.sourceType = sourceType;
	picker.delegate = self;
	picker.allowsEditing = YES; // даём подрезать/подвинуть фото под экран
	_photoPresenter = [[MAPhotoPresenter alloc] init];
	[_photoPresenter showPicker:picker inController:self anchor:self.sheetAnchor];
}

#pragma mark - UIActionSheetDelegate

- (void)actionSheet:(UIActionSheet *)actionSheet didDismissWithButtonIndex:(NSInteger)buttonIndex {
	if (actionSheet.tag != kWallpaperSheetTag || buttonIndex < 0 || buttonIndex == actionSheet.cancelButtonIndex) return;

	if (actionSheet.destructiveButtonIndex != -1 && buttonIndex == actionSheet.destructiveButtonIndex) {
		[[MAWallpaperStore sharedStore] clearWallpaper];
		[self.tableView reloadData];
		return;
	}

	BOOL cameraAvailable = [UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera];
	if (buttonIndex == 0) {
		[self presentWallpaperPickerWithSourceType:UIImagePickerControllerSourceTypePhotoLibrary];
	} else if (buttonIndex == 1 && cameraAvailable) {
		[self presentWallpaperPickerWithSourceType:UIImagePickerControllerSourceTypeCamera];
	}
}

#pragma mark - UIImagePickerControllerDelegate

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary *)info {
	// allowsEditing=YES отдаёт и оригинал, и обрезанный кадр — обоям нужен
	// именно EditedImage, чтобы учесть, как пользователь его подвинул/подрезал.
	UIImage *image = info[UIImagePickerControllerEditedImage] ?: info[UIImagePickerControllerOriginalImage];
	[_photoPresenter closePicker:picker];
	if (image) {
		[[MAWallpaperStore sharedStore] setWallpaperImage:image];
		[self.tableView reloadData];
	}
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
	[_photoPresenter closePicker:picker];
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
	[tableView deselectRowAtIndexPath:indexPath animated:YES];
	if (indexPath.section == MAAppearanceSectionStyle) {
		[MATheme sharedTheme].expressive = (indexPath.row == 1);
		return;
	}
	if (indexPath.section != MAAppearanceSectionWallpaper) return;
	[self presentWallpaperOptions];
}

@end
