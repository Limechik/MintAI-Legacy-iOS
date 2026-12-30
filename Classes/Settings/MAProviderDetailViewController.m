#import "MAProviderDetailViewController.h"
#import "MAMaterialDialog.h"
#import "MAWindowLayout.h"
#import "MALocalProvider.h"
#import "MAOpenAICompatibleProvider.h"
#import "MAModelPickerViewController.h"
#import "MALocalization.h"
#import "MATheme.h"

typedef NS_ENUM(NSInteger, MADetailRow) {
	MADetailRowBaseURL,
	MADetailRowModel,
	MADetailRowAPIKey // добавляется в список строк, если provider.requiresAPIKey или это локальный сервер (ключ необязателен)
};

// Инструменты локального сервера.
typedef NS_ENUM(NSInteger, MALocalToolRow) {
	MALocalToolRowPreset,
	MALocalToolRowCheck
};

@interface MAProviderDetailViewController () <UITextFieldDelegate, UIActionSheetDelegate>

@property (nonatomic, strong) id<MAConfigurableProvider> provider;
@property (nonatomic, copy) BOOL (^isActiveBlock)(void);
@property (nonatomic, copy) void (^activateBlock)(void);
@property (nonatomic, copy) void (^saveBlock)(void);

@property (nonatomic, strong) UITextField *baseURLField;
@property (nonatomic, strong) UITextField *modelField;
@property (nonatomic, strong) UITextField *apiKeyField;
@property (nonatomic, assign) BOOL checkingConnection; // идёт запрос списка моделей

@end

@implementation MAProviderDetailViewController

- (instancetype)initWithProvider:(id<MAConfigurableProvider>)provider
                        isActive:(BOOL (^)(void))isActiveBlock
                        activate:(void (^)(void))activateBlock
                            save:(void (^)(void))saveBlock {
	self = [super initWithStyle:UITableViewStyleGrouped];
	if (self) {
		_provider = provider;
		_isActiveBlock = [isActiveBlock copy];
		_activateBlock = [activateBlock copy];
		_saveBlock = [saveBlock copy];
	}
	return self;
}

- (void)viewDidLoad {
	[super viewDidLoad];
	self.title = self.provider.displayName;
}

// Сохраняем при уходе с экрана — не нужна отдельная кнопка Save.
- (void)viewWillDisappear:(BOOL)animated {
	[super viewWillDisappear:animated];
	[self commitFieldValues];
	if (self.saveBlock) self.saveBlock();
}

// Поля могут быть nil: после -reloadFields они пересоздаются только при следующей отрисовке,
// и устаревшие значения не должны затереть то, что уже записано в провайдер.
- (void)commitFieldValues {
	if (self.baseURLField) self.provider.baseURLString = [self trimmed:self.baseURLField.text];
	if (self.modelField) self.provider.model = [self trimmed:self.modelField.text];
	if (self.apiKeyField && [self showsAPIKeyRow]) {
		self.provider.apiKey = [self trimmed:self.apiKeyField.text];
	}
}

// Перечитывает таблицу, показывая текущие значения провайдера (а не набранное в полях).
- (void)reloadFields {
	self.baseURLField = nil;
	self.modelField = nil;
	self.apiKeyField = nil;
	[self.tableView reloadData];
}

// Ключ, вставленный копипастой (с сайта провайдера, из заметок и т.п.),
// нередко тащит за собой конечный перенос строки или пробел. С таким
// значением локальная проверка "apiKey.length == 0" не срабатывает —
// строка не пустая — но NSMutableURLRequest молча отказывается
// проставить HTTP-заголовок, если в значении есть \r или \n, и запрос
// уходит вообще без Authorization. Поэтому чистим все поля при сохранении.
- (NSString *)trimmed:(NSString *)text {
	return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

#pragma mark - Rows

- (BOOL)isLocalServer {
	return [self.provider isKindOfClass:[MALocalProvider class]];
}

// У локального сервера ключ необязателен, но поле нужно: сервер может стоять за прокси с авторизацией.
- (BOOL)showsAPIKeyRow {
	return self.provider.requiresAPIKey || [self isLocalServer];
}

- (NSArray *)catalogModels {
	if (![self.provider isKindOfClass:[MAOpenAICompatibleProvider class]]) return nil;
	return ((MAOpenAICompatibleProvider *)self.provider).catalogModels;
}

- (NSInteger)toolsSection {
	return ([self isLocalServer] || self.catalogModels.count) ? 1 : NSNotFound;
}

- (NSInteger)activeSection {
	return [self toolsSection] == NSNotFound ? 1 : 2;
}

- (NSArray *)rows {
	NSMutableArray *rows = [NSMutableArray arrayWithObjects:@(MADetailRowBaseURL), @(MADetailRowModel), nil];
	if ([self showsAPIKeyRow]) {
		[rows addObject:@(MADetailRowAPIKey)];
	}
	return rows;
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
	return [self activeSection] + (self.activateBlock ? 1 : 0);
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
	if (section == 0) return [self rows].count;
	if (section == [self toolsSection]) return [self isLocalServer] ? 2 : 1;
	return 1; // кнопка "сделать активным"
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
	if (indexPath.section == [self toolsSection]) {
		return [self toolCellForRow:indexPath.row];
	}
	if (indexPath.section == [self activeSection]) {
		return [self activeButtonCell];
	}

	MADetailRow row = [[self rows][indexPath.row] integerValue];

	NSString *identifier = MAThemedReuseID(@"FieldCell");
	UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
	if (!cell) {
		cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
		cell.selectionStyle = UITableViewCellSelectionStyleNone;
	}
	cell.textLabel.text = nil;

	for (UIView *subview in [cell.contentView.subviews copy]) {
		if ([subview isKindOfClass:[UITextField class]]) {
			[subview removeFromSuperview];
		}
	}

	UITextField *field = [[UITextField alloc] initWithFrame:CGRectInset(cell.contentView.bounds, 15, 0)];
	field.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	field.autocorrectionType = UITextAutocorrectionTypeNo;
	field.autocapitalizationType = UITextAutocapitalizationTypeNone;
	field.clearButtonMode = UITextFieldViewModeWhileEditing;
	field.delegate = self;

	MATheme *theme = [MATheme sharedTheme];
	field.textColor = theme.primaryTextColor;
	field.keyboardAppearance = theme.keyboardAppearance;

	NSString *name = nil;
	switch (row) {
		case MADetailRowBaseURL:
			name = @"Base URL";
			field.text = self.provider.baseURLString;
			field.keyboardType = UIKeyboardTypeURL;
			self.baseURLField = field;
			break;
		case MADetailRowModel:
			name = MALocalizedString(@"Модель");
			field.text = self.provider.model;
			self.modelField = field;
			break;
		case MADetailRowAPIKey:
			name = MALocalizedString(@"API-ключ");
			field.text = self.provider.apiKey;
			field.secureTextEntry = YES;
			self.apiKeyField = field;
			break;
	}

	UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 78, 24)];
	label.text = name;
	label.font = [UIFont systemFontOfSize:14];
	label.textColor = theme.secondaryTextColor;
	label.backgroundColor = [UIColor clearColor];
	label.isAccessibilityElement = NO;
	field.accessibilityLabel = name;
	field.leftView = label;
	field.leftViewMode = UITextFieldViewModeAlways;
	[cell.contentView addSubview:field];
	return cell;
}

- (UITableViewCell *)toolCellForRow:(NSInteger)row {
	UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
	                                               reuseIdentifier:MAThemedReuseID(@"ToolCell")];
	cell.textLabel.textAlignment = NSTextAlignmentCenter;
	cell.textLabel.textColor = [MATheme sharedTheme].actionColor;

	if (self.catalogModels.count) {
		cell.textLabel.text = MALocalizedString(@"Выбрать модель");
		cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
	} else if (row == MALocalToolRowPreset) {
		cell.textLabel.text = MALocalizedString(@"Выбрать пресет сервера");
	} else if (self.checkingConnection) {
		cell.textLabel.text = MALocalizedString(@"Подключение…");
		UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:
			[MATheme sharedTheme].dark ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray];
		[spinner startAnimating];
		cell.accessoryView = spinner;
		cell.selectionStyle = UITableViewCellSelectionStyleNone;
	} else {
		cell.textLabel.text = MALocalizedString(@"Проверить подключение и выбрать модель");
	}
	return cell;
}

- (UITableViewCell *)activeButtonCell {
	NSString *identifier = MAThemedReuseID(@"ActiveCell");
	UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
	BOOL isActive = self.isActiveBlock ? self.isActiveBlock() : NO;
	cell.textLabel.text = isActive ? MALocalizedString(@"Активен") : MALocalizedString(@"Сделать активным");
	cell.textLabel.textAlignment = NSTextAlignmentCenter;
	cell.textLabel.textColor = isActive ? [UIColor grayColor] : [MATheme sharedTheme].actionColor;
	cell.selectionStyle = isActive ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleBlue;
	return cell;
}

#pragma mark - UITableViewDelegate

// Базовый класс в тёмной теме красит все подписи в основной цвет — для кнопки
// «Сделать активным» возвращаем её собственный.
- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
	[super tableView:tableView willDisplayCell:cell forRowAtIndexPath:indexPath];
	if (indexPath.section == [self toolsSection]) {
		cell.textLabel.textColor = [MATheme sharedTheme].actionColor;
		return;
	}
	if (indexPath.section != [self activeSection]) return;
	BOOL isActive = self.isActiveBlock ? self.isActiveBlock() : NO;
	cell.textLabel.textColor = isActive ? [UIColor grayColor] : [MATheme sharedTheme].actionColor;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
	[tableView deselectRowAtIndexPath:indexPath animated:YES];

	if (indexPath.section == [self toolsSection]) {
		if (self.catalogModels.count) {
			[self commitFieldValues];
			[self showModels:self.catalogModels];
		} else if (indexPath.row == MALocalToolRowPreset) [self showPresetSheet];
		else [self checkConnection];
		return;
	}
	if (indexPath.section != [self activeSection]) return;

	[self commitFieldValues];
	if (self.activateBlock) self.activateBlock();
	if (self.saveBlock) self.saveBlock();
	[tableView reloadData];
}

#pragma mark - Локальный сервер

- (void)showPresetSheet {
	[self.view endEditing:YES];
	UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:MALocalizedString(@"Пресет сервера")
	                                                   delegate:self
	                                          cancelButtonTitle:nil
	                                     destructiveButtonTitle:nil
	                                          otherButtonTitles:nil];
	[[MATheme sharedTheme] styleActionSheet:sheet];
	for (NSDictionary *preset in [MALocalProvider presets]) {
		[sheet addButtonWithTitle:preset[@"name"]];
	}
	sheet.cancelButtonIndex = [sheet addButtonWithTitle:MALocalizedString(@"Отмена")];
	MAShowSheet(sheet, self.view, self.sheetAnchor);
}

// Подставляет адрес вида http://<хост>:<порт>/v1. Хост берётся из уже введённого адреса;
// если его нет — ставится образец, и фокус уходит в поле, чтобы вписать IP своего ПК.
- (void)actionSheet:(UIActionSheet *)actionSheet didDismissWithButtonIndex:(NSInteger)buttonIndex {
	NSArray *presets = [MALocalProvider presets];
	if (buttonIndex == actionSheet.cancelButtonIndex || buttonIndex < 0 || buttonIndex >= (NSInteger)presets.count) return;

	[self commitFieldValues];
	NSString *host = [self hostOfBaseURL:self.provider.baseURLString];
	BOOL hadHost = (host.length > 0);
	if (!hadHost) host = @"192.168.0.100";

	self.provider.baseURLString = [NSString stringWithFormat:@"http://%@:%@/v1", host, presets[buttonIndex][@"port"]];
	[self reloadFields];

	if (!hadHost) {
		dispatch_async(dispatch_get_main_queue(), ^{
			[self.baseURLField becomeFirstResponder];
		});
	}
}

- (NSString *)hostOfBaseURL:(NSString *)baseURL {
	NSString *base = [self trimmed:baseURL];
	if (base.length == 0) return nil;
	if ([base rangeOfString:@"://"].location == NSNotFound) base = [@"http://" stringByAppendingString:base];
	NSURL *url = [NSURL URLWithString:base]; // в SDK 6.1 метод возвращает id — точка у результата не компилируется
	return url.host;
}

// Запрашивает у сервера список моделей: заодно это проверка, что телефон до него достучался.
- (void)checkConnection {
	if (self.checkingConnection || ![self isLocalServer]) return;

	[self.view endEditing:YES];
	[self commitFieldValues];

	MALocalProvider *local = (MALocalProvider *)self.provider;
	if (local.baseURLString.length == 0) {
		[self showAlertWithTitle:MALocalizedString(@"Ошибка") message:MALocalizedString(@"Адрес сервера не указан.")];
		return;
	}

	self.checkingConnection = YES;
	[self reloadFields];

	__weak typeof(self) weakSelf = self;
	[local fetchModelsWithCompletion:^(NSArray *models, NSError *error) {
		__strong typeof(weakSelf) strongSelf = weakSelf;
		if (!strongSelf) return;

		strongSelf.checkingConnection = NO;
		[strongSelf reloadFields];
		if (!strongSelf.view.window) return; // экран уже закрыли

		if (error) {
			[strongSelf showAlertWithTitle:MALocalizedString(@"Ошибка") message:error.localizedDescription];
			return;
		}
		if (models.count == 0) {
			[strongSelf showAlertWithTitle:MALocalizedString(@"Модели не найдены")
			                       message:MALocalizedString(@"Список моделей пуст.")];
			return;
		}

		[strongSelf showModels:models];
	}];
}

- (void)showModels:(NSArray *)models {
	__weak typeof(self) weakSelf = self;
	MAModelPickerViewController *picker = [[MAModelPickerViewController alloc]
		initWithModels:models selectedModel:self.provider.model onSelect:^(NSString *model) {
			__strong typeof(weakSelf) owner = weakSelf;
			if (!owner) return;
			owner.provider.model = model;
			if (owner.saveBlock) owner.saveBlock();
			[owner reloadFields];
		}];
	[self.navigationController pushViewController:picker animated:YES];
}

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
	MAShowMessage(self.view, title, message);
}

#pragma mark - UITextFieldDelegate

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
	[textField resignFirstResponder];
	return YES;
}

@end
