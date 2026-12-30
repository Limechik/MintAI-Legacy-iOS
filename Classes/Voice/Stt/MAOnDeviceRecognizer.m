#import "MAOnDeviceRecognizer.h"
#import <UIKit/UIKit.h>
#import "MALocalization.h"
#import "MAWav.h"
#import "MASttEngine.h"

static NSError *MAOnDeviceError(NSInteger code, NSString *message) {
	return [NSError errorWithDomain:@"MAVoiceErrorDomain"
	                           code:code
	                       userInfo:@{NSLocalizedDescriptionKey: message}];
}

static NSString *MAMessageForStatus(MASttStatus status) {
	switch (status) {
		case MASTT_ERR_NO_MODEL:
			return MALocalizedString(@"Модель распознавания не установлена");
		case MASTT_ERR_BAD_MODEL:
			return MALocalizedString(@"Файл модели распознавания повреждён");
		case MASTT_ERR_NO_SPEECH:
			return MALocalizedString(@"Речь не распознана — попробуй ещё раз");
		case MASTT_ERR_DECODE:
			return MALocalizedString(@"Речь не распознана — попробуй ещё раз");
		case MASTT_ERR_MEMORY:
			return MALocalizedString(@"Не хватило памяти для распознавания");
		case MASTT_ERR_CANCELLED:
			return MALocalizedString(@"Распознавание отменено");
		case MASTT_ERR_BAD_INPUT:
		default:
			return MALocalizedString(@"Не удалось прочитать запись");
	}
}

@interface MAOnDeviceRecognizer ()
@property (nonatomic, strong) dispatch_queue_t queue;   // serial: движок не потокобезопасен
@property (nonatomic, assign) MASttEngine *engine;      // трогаем только на queue
@property (nonatomic, strong) NSMutableData *cancelFlag;
@end

@implementation MAOnDeviceRecognizer

+ (instancetype)sharedRecognizer {
	static MAOnDeviceRecognizer *shared = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{ shared = [[MAOnDeviceRecognizer alloc] init]; });
	return shared;
}

- (instancetype)init {
	self = [super init];
	if (self) {
		_queue = dispatch_queue_create("com.mintai.stt", DISPATCH_QUEUE_SERIAL);
		_modelPath = [[NSBundle mainBundle] pathForResource:@"ggml-tiny-q5_1" ofType:@"bin"];
		[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(releaseModel:)
			name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
		[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(releaseModel:)
			name:UIApplicationDidEnterBackgroundNotification object:nil];
	}
	return self;
}

- (BOOL)isModelInstalled {
	if (!self.modelPath.length) return NO;
	NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:self.modelPath error:nil];
	return attrs != nil && [attrs fileSize] > 0;
}

- (void)releaseModel:(NSNotification *)note {
	[self reloadModel];
}

- (void)reloadModel {
	dispatch_async(self.queue, ^{
		if (self.engine) {
			MASttEngineFree(self.engine);
			self.engine = NULL;
		}
	});
}

- (void)finishWithText:(NSString *)text error:(NSError *)error completion:(MAOnDeviceCompletion)completion {
	if (!completion) return;
	dispatch_async(dispatch_get_main_queue(), ^{ completion(text, error); });
}

- (void)cancel {
	if (self.cancelFlag) __atomic_store_n((int *)self.cancelFlag.mutableBytes, 1, __ATOMIC_RELAXED);
	self.cancelFlag = nil;
}

- (void)transcribeWAVAtPath:(NSString *)path language:(NSString *)language completion:(MAOnDeviceCompletion)completion {
	[self cancel];
	NSMutableData *flag = [NSMutableData dataWithLength:sizeof(int)];
	self.cancelFlag = flag;
	int *cancel = flag.mutableBytes;
	NSString *modelPath = self.modelPath;
	dispatch_async(self.queue, ^{
		@autoreleasepool {
			// Сохраняем флаг до окончания фоновой работы, включая отменённую.
			if (__atomic_load_n((int *)flag.mutableBytes, __ATOMIC_RELAXED)) {
				[self finishWithText:nil error:MAOnDeviceError(MASTT_ERR_CANCELLED, MAMessageForStatus(MASTT_ERR_CANCELLED)) completion:completion];
				return;
			}
			NSData *file = path ? [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil] : nil;
			MAWavInfo info;
			if (!file || MAWavParse(file.bytes, file.length, &info) != MAWAV_OK) {
				[self finishWithText:nil error:MAOnDeviceError(MASTT_ERR_BAD_INPUT, MAMessageForStatus(MASTT_ERR_BAD_INPUT)) completion:completion];
				return;
			}
			if (info.sample_rate != MASttEngineSampleRate()) {
				[self finishWithText:nil error:MAOnDeviceError(MASTT_ERR_BAD_INPUT, MAMessageForStatus(MASTT_ERR_BAD_INPUT)) completion:completion];
				return;
			}

			if (!self.engine) {
				MASttStatus loadStatus = MASTT_OK;
				self.engine = MASttEngineLoad(modelPath.fileSystemRepresentation, &loadStatus);
				if (!self.engine) {
					[self finishWithText:nil error:MAOnDeviceError(loadStatus, MAMessageForStatus(loadStatus)) completion:completion];
					return;
				}
			}

			// В звонке перед фразой возможна тишина. Сохраняем последние 12 секунд,
			// чтобы длинная пауза перед началом речи не обрезала конец вопроса.
			size_t capacity = (size_t)MASttEngineMaxSeconds() * (size_t)MASttEngineSampleRate();
			size_t frames = MAWavFrameCount(&info);
			if (frames > capacity + 10 * MASttEngineSampleRate()) {
				[self finishWithText:nil error:MAOnDeviceError(MASTT_ERR_BAD_INPUT, MAMessageForStatus(MASTT_ERR_BAD_INPUT)) completion:completion];
				return;
			}
			float *samples = (float *)malloc(sizeof(float) * (frames > 0 ? frames : 1));
			if (!samples) {
				[self finishWithText:nil error:MAOnDeviceError(MASTT_ERR_MEMORY, MAMessageForStatus(MASTT_ERR_MEMORY)) completion:completion];
				return;
			}
			size_t count = MAWavDecodeMono(file.bytes, file.length, &info, samples, frames);

			char text[4096];
			MASttEngineSetLanguage(self.engine, language.UTF8String);
			size_t skip = count > capacity ? count - capacity : 0;
			MASttStatus status = MASttEngineTranscribe(self.engine, samples + skip, count - skip, info.sample_rate, cancel, text, sizeof(text));
			free(samples);

			if (status != MASTT_OK) {
				[self finishWithText:nil error:MAOnDeviceError(status, MAMessageForStatus(status)) completion:completion];
				return;
			}
			NSString *result = [[NSString stringWithUTF8String:text]
			                    stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
			if (result.length == 0) {
				[self finishWithText:nil error:MAOnDeviceError(MASTT_ERR_NO_SPEECH, MAMessageForStatus(MASTT_ERR_NO_SPEECH)) completion:completion];
				return;
			}
			[self finishWithText:result error:nil completion:completion];
		}
	});
}

@end
