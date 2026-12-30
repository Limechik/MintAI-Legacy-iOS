#import "MAVoiceSettingsViewController.h"
#import "MAMaterialDialog.h"
#import "MAWindowLayout.h"
#import "MAVoiceService.h"
#import "MAProviderDetailViewController.h"
#import "MACallOptions.h"
#import "MAProvidersSettingsViewController.h"
#import "MAProviderRegistry.h"
#import "MALocalization.h"
#import "MATheme.h"

static NSString *const kVoiceCellIdentifier = @"VoiceCell";
static NSString *const kVoiceSwitchCellIdentifier = @"VoiceSwitchCell";

static const NSInteger kStyleSheetTag = 400;
static const NSInteger kRateSheetTag = 401;
static const NSInteger kLanguageSheetTag = 402;
static const NSInteger kVoiceTag = 403;
static const NSInteger kPauseTag = 404;
static const NSInteger kSensitivityTag = 405;
static const NSInteger kChatVoiceTag = 406;
static NSString *const kVoices[] = { @"VoxSynth", @"Fish Audio", @"ElevenLabs" };
static NSString *const kPauses[] = { @"0,65 с", @"1,1 с", @"1,8 с" };
static NSString *const kSensitivity[] = { @"Низкая", @"Средняя", @"Высокая" };
typedef NS_ENUM(NSInteger, MAVoiceRow) {
	MACallAI, MACallPause, MACallSensitivity, MAEngine, MAPreview,
	MAKey, MAVoiceID, MAVoiceModel,
	MASpeechRowAutoSpeak, MASpeechRowStyle, MASpeechRowRate, MACopyCallVoice
};
static NSString *const kDictationLanguages[] = { @"Русский", @"Английский" };

static NSString *const kVoiceStyleTitles[] = { @"Стандартный", @"Мужской", @"Женский" };
static const NSInteger kVoiceStyleCount = 3;
static NSString *const kSpeechRateTitles[] = { @"Медленно", @"Обычно", @"Быстро" };
static const NSInteger kSpeechRateValues[] = { 140, 170, 210 };
static const NSInteger kSpeechRateCount = 3;

@interface MAVoiceSettingsViewController () <UIActionSheetDelegate, UIAlertViewDelegate>
@property (nonatomic, strong) MASpeechOptions *editingOptions;
@property (nonatomic, copy) NSArray *chatRows;
@end

@implementation MAVoiceSettingsViewController

- (instancetype)init {
	self = [super initWithStyle:UITableViewStyleGrouped];
	if (self) {
		self.title = MALocalizedString(@"Голос");
	}
	return self;
}

+ (NSString *)summary {
	if ([MASpeechOptions chat].voice != MATTSVox) return [MASpeechOptions chat].voiceName;
	NSInteger style = MAX(0, MIN([MAVoiceService sharedService].voiceStyle, kVoiceStyleCount - 1));
	return MALocalizedString(kVoiceStyleTitles[style]);
}

- (void)viewDidLoad {
	[super viewDidLoad];
	[self updateChatRows];
	[[NSNotificationCenter defaultCenter] addObserver:self
	                                          selector:@selector(languageDidChange:)
	                                              name:MALanguageDidChangeNotification
	                                            object:nil];
}

- (void)dealloc {
	[[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)languageDidChange:(NSNotification *)notification {
	self.title = MALocalizedString(@"Голос");
	[self.tableView reloadData];
}

- (void)viewWillAppear:(BOOL)animated {
	[super viewWillAppear:animated];
	[self updateChatRows];
	[self.tableView reloadData];
}

- (void)updateChatRows {
	MASpeechOptions *chat = [MASpeechOptions chat];
	if (chat.voice == MATTSVox) {
		self.chatRows = @[@(MASpeechRowAutoSpeak), @(MAEngine), @(MASpeechRowStyle), @(MASpeechRowRate), @(MAPreview)];
		return;
	}
	NSMutableArray *rows = [@[@(MASpeechRowAutoSpeak), @(MAEngine)] mutableCopy];
	MACallOptions *call = [MACallOptions shared];
	if (chat.voice == call.voice && !chat.apiKey.length && !call.configurationError) {
		[rows addObject:@(MACopyCallVoice)];
	}
	[rows addObjectsFromArray:@[@(MAKey), @(MAVoiceID), @(MAVoiceModel), @(MAPreview)]];
	self.chatRows = rows;
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
	return 3;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
	if (section == 0) return [MAVoiceService sharedService].sttMode == MAVoiceSTTModeOnDevice ? 2 : 3;
	if (section == 1) return [MACallOptions shared].voice == MATTSVox ? MAPreview + 1 : MAVoiceModel + 1;
	return self.chatRows.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
	if (section == 0) return MALocalizedString(@"Голосовой ввод");
	if (section == 1) return MALocalizedString(@"Голосовой звонок");
	return MALocalizedString(@"Озвучка в чате");
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
	if (indexPath.section == 0) {
		MAVoiceService *voice = [MAVoiceService sharedService];
		UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
		if (indexPath.row == 0) {
			cell.textLabel.text = MALocalizedString(@"На устройстве");
			UIControl<MAToggle> *toggle = MANewToggle();
			toggle.on = voice.sttMode == MAVoiceSTTModeOnDevice;
			[toggle addTarget:self action:@selector(localModeChanged:) forControlEvents:UIControlEventValueChanged];
			cell.accessoryView = toggle;
			cell.selectionStyle = UITableViewCellSelectionStyleNone;
		} else {
			cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
			if (indexPath.row == 1) {
				cell.textLabel.text = MALocalizedString(@"Язык диктовки");
				cell.detailTextLabel.text = MALocalizedString(kDictationLanguages[[voice.dictationLanguage isEqualToString:@"en"] ? 1 : 0]);
			} else {
				cell.textLabel.text = MALocalizedString(@"Сервер");
				cell.detailTextLabel.text = voice.sttProvider.model;
			}
		}
		return cell;
	}
	if (indexPath.section == 1) return [self voiceCell:indexPath.row options:[MACallOptions shared]];
	NSInteger row = [self.chatRows[indexPath.row] integerValue];
	if (row == MASpeechRowAutoSpeak || row == MASpeechRowStyle || row == MASpeechRowRate)
		return [self speechCellForTableView:tableView row:row];
	return [self voiceCell:row options:[MASpeechOptions chat]];
}

- (UITableViewCell *)voiceCell:(NSInteger)row options:(MASpeechOptions *)o {
	BOOL chat = o == [MASpeechOptions chat];
	UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
	cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
	cell.textLabel.font = [UIFont boldSystemFontOfSize:15];
	cell.detailTextLabel.font = [UIFont systemFontOfSize:14];
	cell.detailTextLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
	switch (row) {
		case MACallAI:
			cell.textLabel.text = MALocalizedString(@"Модель чата");
			cell.detailTextLabel.text = [MAProviderRegistry sharedRegistry].activeProvider.model;
			break;
		case MACallPause:
			cell.textLabel.text = MALocalizedString(@"Пауза до отправки");
			cell.detailTextLabel.text = MALocalizedString(kPauses[[MACallOptions shared].pauseIndex]);
			break;
		case MACallSensitivity:
			cell.textLabel.text = MALocalizedString(@"Чувствительность");
			cell.detailTextLabel.text = MALocalizedString(kSensitivity[[MACallOptions shared].sensitivity]);
			break;
		case MAEngine:
			cell.textLabel.text = MALocalizedString(chat ? @"Синтезатор" : @"Озвучка звонка");
			cell.detailTextLabel.text = o.voiceName;
			break;
		case MAKey:
			cell.textLabel.text = MALocalizedString(@"API-ключ");
			cell.detailTextLabel.text = o.apiKey.length ? @"••••••" : MALocalizedString(@"Ключ не задан");
			break;
		case MAVoiceID:
			cell.textLabel.text = @"Voice ID";
			cell.detailTextLabel.text = o.voiceID;
			break;
		case MAVoiceModel:
			cell.textLabel.text = MALocalizedString(@"Модель голоса");
			cell.detailTextLabel.text = o.model;
			break;
		case MACopyCallVoice:
			cell.textLabel.text = MALocalizedString(@"Скопировать из звонка");
			cell.accessoryType = UITableViewCellAccessoryNone;
			break;
		case MAPreview:
			cell.textLabel.text = MALocalizedString(chat ? @"Проверить озвучку" : @"Проверить голос звонка");
			cell.accessoryType = UITableViewCellAccessoryNone;
			break;
	}
	cell.textLabel.adjustsFontSizeToFitWidth = YES;
	return cell;
}

- (void)selectVoiceRow:(NSInteger)row options:(MASpeechOptions *)o {
	[[MAVoiceService sharedService] stopSpeaking];
	BOOL chat = o == [MASpeechOptions chat];
	switch (row) {
		case MACallAI: {
			MAProvidersSettingsViewController *vc = [[MAProvidersSettingsViewController alloc] initWithKind:MAProvidersKindChat];
			[self.navigationController pushViewController:vc animated:YES];
			break;
		}
		case MAEngine:
			[self presentOptionsWithTag:chat ? kChatVoiceTag : kVoiceTag
				title:MALocalizedString(chat ? @"Озвучка в чате" : @"Озвучка звонка") options:kVoices count:3];
			break;
		case MACallPause:
			[self presentOptionsWithTag:kPauseTag title:MALocalizedString(@"Пауза до отправки") options:kPauses count:3];
			break;
		case MACallSensitivity:
			[self presentOptionsWithTag:kSensitivityTag title:MALocalizedString(@"Чувствительность") options:kSensitivity count:3];
			break;
		case MACopyCallVoice: {
			MACallOptions *call = [MACallOptions shared];
			if (chat && o.voice == call.voice && !o.apiKey.length && !call.configurationError) {
				o.voiceID = call.voiceID;
				o.model = call.model;
				o.apiKey = call.apiKey;
			}
			[self updateChatRows];
			[self.tableView reloadData];
			break;
		}
		case MAPreview: {
			MAVoiceService *voice = [MAVoiceService sharedService];
			__weak UIView *host = self.view;
			voice.errorHandler = ^(NSString *message) {
				MAShowMessage(host, MALocalizedString(@"Голос"), message);
			};
			BOOL english = o.voice != MATTSVox && [voice.dictationLanguage isEqualToString:@"en"];
			if (chat) [voice speakText:english ? @"Hello! This is how chat replies sound." : @"Привет! Так звучат ответы в чате."];
			else [voice speakCallText:english ? @"Hello, this is a voice test." : @"Привет! Так звучит мой голос в звонке."];
			break;
		}
		case MAKey:
		case MAVoiceID:
		case MAVoiceModel: {
			self.editingOptions = o;
			NSString *fieldName = row == MAKey ? MALocalizedString(@"API-ключ") :
				(row == MAVoiceID ? @"Voice ID" : MALocalizedString(@"Модель голоса"));
			UIAlertView *editor = [[UIAlertView alloc] initWithTitle:o.voiceName message:fieldName delegate:self
				cancelButtonTitle:MALocalizedString(@"Отмена") otherButtonTitles:MALocalizedString(@"Готово"), nil];
			editor.tag = row;
			editor.alertViewStyle = row == MAKey ? UIAlertViewStyleSecureTextInput : UIAlertViewStylePlainTextInput;
			UITextField *field = [editor textFieldAtIndex:0];
			field.autocapitalizationType = UITextAutocapitalizationTypeNone;
			field.autocorrectionType = UITextAutocorrectionTypeNo;
			field.clearButtonMode = UITextFieldViewModeWhileEditing;
			field.text = row == MAKey ? o.apiKey : (row == MAVoiceID ? o.voiceID : o.model);
			[editor show];
			break;
		}
	}
}

- (void)alertView:(UIAlertView *)alert clickedButtonAtIndex:(NSInteger)index {
	MASpeechOptions *o = self.editingOptions;
	self.editingOptions = nil;
	if (index != 1 || !o) return;
	NSString *value = [[alert textFieldAtIndex:0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
	if (alert.tag == MAKey) o.apiKey = value;
	if (alert.tag == MAVoiceID) o.voiceID = value;
	if (alert.tag == MAVoiceModel) o.model = value;
	[self updateChatRows];
	[self.tableView reloadData];
}

- (void)viewWillDisappear:(BOOL)animated {
	[super viewWillDisappear:animated];
	[[MAVoiceService sharedService] stopSpeaking];
}

- (void)localModeChanged:(UIControl<MAToggle> *)sender {
	[MAVoiceService sharedService].sttMode = sender.on ? MAVoiceSTTModeOnDevice : MAVoiceSTTModeServer;
	[self.tableView reloadData];
}

- (UITableViewCell *)speechCellForTableView:(UITableView *)tableView row:(NSInteger)row {
	MAVoiceService *voice = [MAVoiceService sharedService];

	if (row == MASpeechRowAutoSpeak) {
		UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:MAThemedReuseID(kVoiceSwitchCellIdentifier)];
		if (!cell) {
			cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
			                              reuseIdentifier:MAThemedReuseID(kVoiceSwitchCellIdentifier)];
			UIControl<MAToggle> *toggle = MANewToggle();
			[toggle addTarget:self action:@selector(autoSpeakSwitchChanged:) forControlEvents:UIControlEventValueChanged];
			cell.accessoryView = toggle;
			cell.selectionStyle = UITableViewCellSelectionStyleNone;
		}
		cell.textLabel.text = MALocalizedString(@"Озвучивать все ответы");
		cell.textLabel.adjustsFontSizeToFitWidth = YES;
		((UIControl<MAToggle> *)cell.accessoryView).on = voice.autoSpeak;
		return cell;
	}

	UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:MAThemedReuseID(kVoiceCellIdentifier)];
	if (!cell) {
		cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
		                              reuseIdentifier:MAThemedReuseID(kVoiceCellIdentifier)];
	}

	cell.selectionStyle = UITableViewCellSelectionStyleBlue;
	if (row == MASpeechRowStyle) {
		cell.textLabel.text = MALocalizedString(@"Голос");
		cell.detailTextLabel.text = [[self class] summary];
		cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
	} else if (row == MASpeechRowRate) {
		cell.textLabel.text = MALocalizedString(@"Скорость речи");
		NSString *rateTitle = MALocalizedString(@"Обычно");
		for (NSInteger i = 0; i < kSpeechRateCount; i++) {
			if (voice.speechRate == kSpeechRateValues[i]) rateTitle = MALocalizedString(kSpeechRateTitles[i]);
		}
		cell.detailTextLabel.text = rateTitle;
		cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
	}
	return cell;
}

- (void)autoSpeakSwitchChanged:(UIControl<MAToggle> *)sender {
	[MAVoiceService sharedService].autoSpeak = sender.on;
}

#pragma mark - Действия

- (void)presentOptionsWithTag:(NSInteger)tag title:(NSString *)title options:(NSString *const *)options count:(NSInteger)count {
	UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:title
	                                                     delegate:self
	                                            cancelButtonTitle:nil
	                                       destructiveButtonTitle:nil
	                                            otherButtonTitles:nil];
	sheet.tag = tag;
	[[MATheme sharedTheme] styleActionSheet:sheet];
	for (NSInteger i = 0; i < count; i++) {
		[sheet addButtonWithTitle:MALocalizedString(options[i])];
	}
	sheet.cancelButtonIndex = [sheet addButtonWithTitle:MALocalizedString(@"Отмена")];
	MAShowSheet(sheet, self.view, self.sheetAnchor);
}

#pragma mark - UIActionSheetDelegate

- (void)actionSheet:(UIActionSheet *)actionSheet didDismissWithButtonIndex:(NSInteger)buttonIndex {
	if (buttonIndex < 0 || buttonIndex == actionSheet.cancelButtonIndex) return;
	if (actionSheet.tag >= kVoiceTag && actionSheet.tag <= kChatVoiceTag && buttonIndex < 3) {
		MACallOptions *options = [MACallOptions shared];
		if (actionSheet.tag == kChatVoiceTag) [MASpeechOptions chat].voice = buttonIndex;
		if (actionSheet.tag == kVoiceTag) options.voice = buttonIndex;
		if (actionSheet.tag == kPauseTag) options.pauseIndex = buttonIndex;
		if (actionSheet.tag == kSensitivityTag) options.sensitivity = buttonIndex;
		[self updateChatRows];
		[self.tableView reloadData];
		return;
	}

	MAVoiceService *voice = [MAVoiceService sharedService];
	if (actionSheet.tag == kLanguageSheetTag && buttonIndex < 2) {
		voice.dictationLanguage = buttonIndex == 1 ? @"en" : @"ru";
		[self.tableView reloadData];
		return;
	} else if (actionSheet.tag == kStyleSheetTag && buttonIndex < kVoiceStyleCount) {
		voice.voiceStyle = buttonIndex;
	} else if (actionSheet.tag == kRateSheetTag && buttonIndex < kSpeechRateCount) {
		voice.speechRate = kSpeechRateValues[buttonIndex];
	} else {
		return;
	}
	[self.tableView reloadData];
	if ([MASpeechOptions chat].voice == MATTSVox) [self selectVoiceRow:MAPreview options:[MASpeechOptions chat]];
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
	[tableView deselectRowAtIndexPath:indexPath animated:YES];
	if (indexPath.section == 1) {
		[self selectVoiceRow:indexPath.row options:[MACallOptions shared]];
		return;
	}
	if (indexPath.section == 0) {
		if (indexPath.row == 1) {
			[self presentOptionsWithTag:kLanguageSheetTag title:MALocalizedString(@"Язык диктовки")
				options:kDictationLanguages count:2];
		} else if (indexPath.row == 2) {
			MAVoiceService *voice = [MAVoiceService sharedService];
			MAProviderDetailViewController *detail = [[MAProviderDetailViewController alloc]
				initWithProvider:voice.sttProvider isActive:nil activate:nil
				save:^{ [voice persistSettingsForProvider:voice.sttProvider]; }];
			[self.navigationController pushViewController:detail animated:YES];
		}
		return;
	}

	NSInteger row = [self.chatRows[indexPath.row] integerValue];
	switch (row) {
		case MASpeechRowStyle:
			[self presentOptionsWithTag:kStyleSheetTag title:MALocalizedString(@"Голос") options:kVoiceStyleTitles count:kVoiceStyleCount];
			break;
		case MASpeechRowRate:
			[self presentOptionsWithTag:kRateSheetTag title:MALocalizedString(@"Скорость речи") options:kSpeechRateTitles count:kSpeechRateCount];
			break;
		default:
			[self selectVoiceRow:row options:[MASpeechOptions chat]];
			break;
	}
}

@end
