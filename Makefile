export THEOS_DEVICE_IP =

# Theos собирает каждый срез со своим SDK, затем вызывает lipo и подписывает приложение.
ARCHS = armv7 arm64
TARGET = iphone:clang
SDKVERSION = 6.1
TARGET_OS_DEPLOYMENT_VERSION = 6.0
SDKVERSION_arm64 = 7.1
TARGET_OS_DEPLOYMENT_VERSION_arm64 = 7.0
THEOS_PLATFORM_DEB_COMPRESSION_TYPE = gzip

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = MintAI

# ldid -S по умолчанию подписывает без entitlements вообще — из-за этого
# Keychain (API-ключи) не переживает перезапуск приложения. Подписываем
# с явным application-identifier/keychain-access-groups.
MintAI_CODESIGN_FLAGS = -Sentitlements.plist

MintAI_FILES = \
	main.m \
	Classes/App/MAAppDelegate.m \
	Classes/App/MALocalization.m \
	Classes/App/MATheme.m \
	Classes/App/MAWindowLayout.m \
	Classes/App/MAMaterialArtwork.m \
	Classes/App/MAMaterialMotion.m \
	Classes/App/MAMaterialNavigation.m \
	Classes/App/MAMaterialSwitch.m \
	Classes/App/MAMaterialDialog.m \
	Classes/App/MAThemedTableViewController.m \
	Classes/Chat/MAChatViewController.m \
	Classes/Chat/MAChatMessageCell.m \
	Classes/Chat/MAChatImageCell.m \
	Classes/Chat/MAPhotoBubbleView.m \
	Classes/Chat/MAChatItem.m \
	Classes/Chat/MAWallpaperStore.m \
	Classes/Chat/MAMarkdownRenderer.m \
	Classes/Chat/MAMarkdownView.m \
	Vendor/md4c/md4c.c \
	Vendor/md4c/entity.c \
	Classes/Settings/MASettingsViewController.m \
	Classes/Settings/MASearchableListController.m \
	Classes/Settings/MAProvidersSettingsViewController.m \
	Classes/Settings/MAInstructionsSettingsViewController.m \
	Classes/Settings/MAVoiceSettingsViewController.m \
	Classes/Settings/MAAppearanceSettingsViewController.m \
	Classes/Settings/MALanguageSettingsViewController.m \
	Classes/Settings/MAInstructionsStore.m \
	Classes/Settings/MAPrivacySettings.m \
	Classes/Crypto/MAVault.m \
	Classes/Lock/MAAppLock.m \
	Classes/Lock/MAPINViewController.m \
	Classes/Settings/MAInstructionsViewController.m \
	Classes/History/MAChatSession.m \
	Classes/History/MAChatHistoryStore.m \
	Classes/History/MAChatHistoryViewController.m \
	Classes/Providers/MAMessage.m \
	Classes/Providers/MAConfigurableProvider.m \
	Classes/Providers/MAHTTPClient.m \
	Classes/Providers/MAChatStream.m \
	Classes/Providers/MAEventStream.c \
	Classes/Providers/MAOpenAICompatibleProvider.m \
	Classes/Providers/MADeepSeekProvider.m \
	Classes/Providers/MAOpenAIProvider.m \
	Classes/Providers/MAOpenRouterProvider.m \
	Classes/Providers/MAMistralProvider.m \
	Classes/Providers/MAGeminiProvider.m \
	Classes/Providers/MALocalProvider.m \
	Classes/Providers/MACustomProvider.m \
	Classes/Providers/MAClaudeProvider.m \
	Classes/Providers/MAProviderRegistry.m \
	Classes/Providers/MAOpenAICompatibleImageProvider.m \
	Classes/Providers/MAOpenAIImageProvider.m \
	Classes/Providers/MAOpenRouterImageProvider.m \
	Classes/Providers/MACustomImageProvider.m \
	Classes/Providers/MAImageProviderRegistry.m \
	Classes/Providers/MAKeychain.m \
	Classes/Settings/MAProviderDetailViewController.m \
	Classes/Settings/MAModelPickerViewController.m \
	Classes/Voice/MAVoiceProvider.m \
	Classes/Voice/MAVoiceService.m \
	Classes/Voice/MACallOptions.m \
	Classes/Voice/MACallViewController.m \
	Classes/Voice/MAMintWaveView.m \
	Classes/Voice/Vox/MAVoxCore.c \
	Classes/Voice/Vox/FormantCore.c \
	Classes/Voice/Vox/Phonemes.c \
	Classes/Voice/Vox/Stress.c \
	Classes/Voice/Stt/MAFbank.c \
	Classes/Voice/Stt/MAWav.c \
	Classes/Voice/Stt/MASttEngine.c \
	Classes/Voice/Stt/MAHalf.c \
	Vendor/whisper/ggml.c \
	Vendor/whisper/ggml-alloc.c \
	Vendor/whisper/ggml-backend.c \
	Vendor/whisper/ggml-quants.c \
	Vendor/whisper/whisper.cpp \
	Classes/Voice/Stt/MAOnDeviceRecognizer.m

# Распознавание на устройстве (Classes/Voice/Stt): WAV и whisper.cpp. Десктопная
# проверка — Tools/ (make -C Tools test).
# Озвучку делает собственный формантный синтезатор VoxSynth (Classes/Voice/Vox):
# чистый C, без внешних зависимостей и файлов данных. Десктопная проверка — Tools/.

MintAI_CFLAGS = -fobjc-arc -Wall \
	-IClasses \
	-IClasses/App \
	-IClasses/Chat \
	-IClasses/Settings \
	-IClasses/History \
	-IClasses/Crypto \
	-IClasses/Lock \
	-IClasses/Providers \
	-IClasses/Voice \
	-IClasses/Voice/Vox \
	-IClasses/Voice/Stt \
	-IVendor/https \
	-IVendor/md4c \
	-IVendor/whisper \
	-fwrapv
ifeq ($(THEOS_CURRENT_ARCH),arm64)
# Общий с iOS 6 код использует методы UIKit, объявленные устаревшими в SDK 7.
MintAI_CFLAGS += -Wno-error=deprecated-declarations
endif
MintAI_CCFLAGS = -std=c++14 -stdlib=libc++
$(foreach source,$(wildcard Vendor/whisper/*.c Vendor/whisper/*.cpp),$(eval $(source)_CFLAGS = -O3 -DNDEBUG -Wno-error))
MintAI_FRAMEWORKS = UIKit Foundation CoreGraphics CoreText ImageIO Security QuartzCore AVFoundation
# Для whisper.cpp нужна системная libc++ из iOS 6.
MintAI_LDFLAGS = -stdlib=libc++ -lc++ -L$(THEOS_PROJECT_DIR)/Vendor/https -lcurl -lmbedtls -lmbedx509 -lmbedcrypto

include $(THEOS_MAKE_PATH)/application.mk

# Установка на подключённое по USB устройство (нужен ideviceinstaller или ssh):
# make package install
