# MintAI 1.2

**[Русский](#ru)** | **[English](#en)**

---

<a id="ru"></a>

## Русский

Нативный ИИ-клиент для 32- и 64-битных iPhone и iPad, собирается через [Theos](https://theos.dev).
Чат с любым OpenAI-совместимым сервером, Claude и Gemini, генерация картинок, озвучка ответов встроенным синтезатором речи и интерфейс в стиле iOS 6.

- Версия 1.2, сборка 18
- Пакет / Bundle ID: `com.lime.mintai`
- Автор: Lime
- Минимальная версия системы — iOS 6.0 для `armv7` и iOS 7.0 для `arm64`.
- Языки интерфейса: русский (по умолчанию) и English

### Возможности

**Чат**
- Потоковый ответ включён по умолчанию. В чате с Claude и OpenAI-совместимыми серверами текст появляется по мере получения. Нажмите «Стоп», чтобы оставить уже показанную часть. Озвучка начинается после завершения ответа. Обычный JSON также поддерживается. Если сервер отклоняет параметр `stream`, выключите «Настройки → ИИ → Потоковый ответ».
- Для проверки разбора SSE выполните `make -C Tools test-stream`. В репозитории есть модель Whisper и библиотеки HTTPS для обеих архитектур. Theos и SDK устанавливаются отдельно.
- На iPad в окне шириной от 720 точек откройте «История» и выберите беседу слева. Справа можно продолжить диалог. При меньшей ширине список и беседа занимают окно по очереди. Кнопка «История» возвращает к списку. Черновики хранятся в памяти до выхода из приложения.
- В чате доступны 8 встроенных профилей и 290 профилей из локального каталога. В настройках чата найдите сервис по имени или адресу, проверьте домен, введите ключ этого сервиса и нажмите «Выбрать модель» → «Сделать активным».
- Каталог работает без сети. Для отправки запросов новым провайдерам нужны HTTPS и доверенный сертификат. Часть сервисов может быть недоступна с iOS 6. Доступ к моделям зависит от аккаунта. Для обновления каталога подготовьте снимок models.dev в файле `snapshot.txt`, выполните `python3 Tools/import_catalog.py snapshot.txt`, проверьте изменения адресов и пересоберите приложение.
- Markdown в сообщениях и ответах модели. [MD4C 0.5.3](https://github.com/mity/md4c/tree/release-0.5.3) и Core Text отображают заголовки, вложенные списки и цитаты, чек-листы, таблицы, выделение и зачёркивание. Широкие таблицы и код можно прокручивать по горизонтали. Кнопка в блоке кода копирует его содержимое, а кнопка под сообщением копирует исходный Markdown.
- Нажатие на ссылку показывает адрес и действия. Для отдельно стоящих HTTPS-изображений доступна загрузка миниатюры по запросу. HTML отображается как текст, `<br>` переносит строку. Лицензия парсера включена в [ресурсы приложения](Resources/md4c-LICENSE.txt). Проверка разбора сообщения запускается командой `make -C Tools test-markdown`.
- Фото в пузырях как в Сообщениях iOS 6: картинка обрезается по контуру пузыря вместе с хвостиком. Так выглядят и прикреплённые фото, и сгенерированные картинки.
- Прикрепление фото через «+» (галерея или камера).
- Свои обои чата (из галереи или с камеры).
- Клавиатура убирается тапом по ленте или началом прокрутки.
- История бесед: сохраняется автоматически, беседу можно открыть и продолжить.
- «Инструкция» (custom instructions): общий системный промпт для всех провайдеров. Уходит в каждый запрос первым сообщением, в ленту и историю не попадает, отключается переключателем без потери текста.

**Изображения**
- Провайдеры генерации: OpenAI (DALL·E), OpenRouter (Image API, модель по умолчанию `google/gemini-2.5-flash-image`) и Custom.
- Ключ у картинок свой, отдельный от чатового.

**Голос**
- Ответы в чате озвучивают **VoxSynth** без интернета, **Fish Audio** или **ElevenLabs**. Для VoxSynth доступны три тембра и три скорости.
- Локальная диктовка на русском и английском языках с редактированием перед отправкой.

**Оформление**
- В разделе «Оформление» выберите классический стиль или Material 3 Expressive. Тёмная тема и обои настраиваются отдельно. Смена стиля применяется сразу.
- Язык интерфейса RU/EN переключается на лету, без перезапуска.

**Безопасность**
- API-ключи хранятся в Keychain, а не в `NSUserDefaults`.

### Требования

- [Theos](https://theos.dev) и переменная `THEOS` (например `export THEOS=/opt/theos`).
- SDK для `armv7` в `$THEOS/sdks/iPhoneOS6.1.sdk` и для `arm64` в `$THEOS/sdks/iPhoneOS7.1.sdk`.
- Для установки нужен rootful-джейлбрейк. Пакет `iphoneos-arm` устанавливает приложение в `/Applications`.
- Обычный `cc` на компьютере (macOS/Linux) для десктопных тестов.

### Сборка и установка

```bash
export THEOS=/opt/theos
make package            # соберёт .deb в ./packages
make package install    # соберёт и установит на устройство
```

Для установки по сети или USB задайте адрес устройства в `Makefile` (`THEOS_DEVICE_IP`) или в окружении:

```bash
export THEOS_DEVICE_IP=192.168.0.10
make package install
```

По умолчанию Theos собирает обе архитектуры, объединяет их через `lipo` и подписывает приложение через `ldid`. Для сборки только под iOS 6 с одним SDK выполните `make package ARCHS=armv7`.

Приложение подписывается через `ldid` с файлом `entitlements.plist` (`application-identifier` и
`keychain-access-groups`, оба равны `com.lime.mintai`). Без entitlements Keychain, а с ним и API-ключи,
не переживают перезапуск приложения. Если меняете Bundle ID, меняйте его синхронно в `control`,
`Resources/Info.plist` и `entitlements.plist`.

### Первый запуск

1. Откройте **Settings → Чат** и выберите провайдера.
2. Введите API-ключ (и при необходимости адрес сервера и модель). Для Custom укажите URL сервера с OpenAI-совместимым API.
3. Вернитесь в **Chat** и пишите. Провайдера можно переключить и кнопкой «Провайдер» прямо в чате.

### Структура проекта

```
MintAI/
├── Makefile, control, entitlements.plist, main.m
├── Resources/                 иконки, картинки интерфейса, Info.plist, en.lproj/Localizable.strings
├── Classes/
│   ├── App/                   AppDelegate, вкладки, локализация, тема (MATheme)
│   ├── Chat/                  экран чата, ячейки, пузыри с фото, markdown, обои
│   ├── History/               сохранённые беседы
│   ├── Providers/             протокол MAProvider и реализации, провайдеры картинок, HTTP-клиент, Keychain
│   ├── Settings/              корневое меню и экраны категорий
│   └── Voice/
│       ├── Vox/               формантный синтезатор речи (чистый C)
│       └── Stt/               обработка WAV, интерфейс к Whisper и ObjC-обёртка
└── Tools/                     десктопные тесты и утилиты для Vox и Stt
```

### Как расширять

**Новый чат-провайдер.** Реализуйте протокол `MAProvider`. Если сервер OpenAI-совместимый, наследуйтесь от
`MAOpenAICompatibleProvider`, как DeepSeek, Mistral и другие. Затем зарегистрируйте провайдера в `MAProviderRegistry`.

**Новый провайдер картинок.** Если у сервера другой формат Image API, наследуйтесь от
`MAOpenAICompatibleImageProvider` и переопределите `imagesURLString` и `requestBodyWithPrompt:size:`
(пример — `MAOpenRouterImageProvider`), затем зарегистрируйте в `MAImageProviderRegistry`.

**Новая строка интерфейса.** Ключ перевода — сам русский текст: `MALocalizedString(@"...")`.
Английский вариант добавьте в `Resources/en.lproj/Localizable.strings` парой `"русский" = "english";`.
Если перевода нет, показывается русский.

**Новый экран настроек.** Наследуйтесь от `MAThemedTableViewController`, идентификаторы ячеек
grouped-таблиц оборачивайте в `MAThemedReuseID()`. Новая категория на корневом экране — case в
`MASettingsCategory` и строка в `kAICategories` / `kAppCategories`.

**Новый цвет темы.** Добавьте свойство в `MATheme` и берите цвет оттуда, а не из констант `UIColor`.

### Озвучка в чате

В разделе **Настройки → Голос → Озвучка в чате → Синтезатор** выберите VoxSynth (по умолчанию), [ElevenLabs](https://elevenlabs.io/docs/api-reference/text-to-speech/convert) или [Fish Audio](https://docs.fish.audio/api-reference/endpoint/openapi-v1/text-to-speech). Для облачного голоса укажите API-ключ, при необходимости измените Voice ID и модель, затем нажмите «Проверить озвучку». Если для звонков выбран и настроен тот же сервис, а в чате ещё нет ключа, кнопка «Скопировать из звонка» перенесёт все три значения. Изменения в чате не меняют настройки звонков.

При включённом «Озвучивать все ответы» приложение читает каждый ответ, при выключенном — только ответы на диктовку. Облачный сервис получает очищенный текст ответа, включая ответы в режиме инкогнито. Проверка голоса и синтез расходуют лимит API. Для остановки нажмите красный микрофон. Уже отправленный запрос отменить на стороне сервиса может быть поздно.

### Локальная озвучка (VoxSynth)

VoxSynth — мой формантный синтезатор русской речи. Ядро лежит в `Classes/Voice/Vox`
(`FormantCore`, `Phonemes`, `Stress`), поверх него обёртка `MAVoxCore`, которая добавляет:

- цифры в слова («2024» → «две тысячи двадцать четыре», «5%» → «пять процентов», «3,5» → «три запятая пять»), всегда в именительном падеже и мужском роде;
- латиницу русской транслитерацией («GPT4» → «гпт четыре»), это не английский синтезатор;
- разбиение текста на предложения, интонация идёт по предложению;
- тембры = высота тона + масштаб формант, громкость тембров выровнена (около −20 дБFS);
- скорость 140 / 170 / 210 = `speed` 0.82 / 1.0 / 1.24.

Воспроизведение: WAV в памяти → `AVAudioPlayer`, очередь кусков и отмена живут в `MAVoiceService`.

Известные ограничения: словарь ударений небольшой (~300 словоформ, остальное — «на последнюю гласную»),
омографы не различаются, вопросительной интонации нет, сокращения не раскрываются.
Словарь расширяется в `Classes/Voice/Vox/Stress.c`. Что добавляет обёртка по сравнению с голым ядром и почему
не используется проигрыватель на AudioQueue из исходного кода VoxSynth — в `Classes/Voice/Vox/README-Vox.md`.

### Голосовой звонок

В чате нажмите **+ → Голосовой звонок**. Перед началом проверьте цепочку распознавания, модели и голоса под именем провайдера. Коснитесь микрофона или волны. Говорите фразами до 12 секунд. Пауза завершает вопрос, после озвучки микрофон включается снова. Касание волны во время фразы отправляет её сразу, во время ответа прерывает его. Кнопка паузы останавливает запись и текущий запрос, красная трубка завершает разговор. При выходе из приложения микрофон отключается.

Кнопка с ползунками открывает **Настройки → Голос**. Здесь меняются язык, распознавание, модель текущего чата, чувствительность, длительность паузы и озвучка звонка. VoxSynth работает локально на русском языке. Для [Fish Audio](https://docs.fish.audio/api-reference/endpoint/openapi-v1/text-to-speech) или [ElevenLabs](https://elevenlabs.io/docs/api-reference/text-to-speech/convert) выберите сервис, введите его API-ключ, при необходимости замените Voice ID и модель, затем нажмите «Проверить голос звонка». Тест использует лимит API.

Локальный Whisper обрабатывает запись на устройстве. Серверное распознавание отправляет аудио выбранному сервису. Модель чата получает расшифровку и контекст беседы. Облачный синтезатор получает текст ответа. Завершённые пары реплик сохраняются в текущем чате с учётом режима инкогнито. Отмена не отзывает данные, которые уже переданы серверу. Для сетевых сервисов звонка используется системная проверка сертификатов iOS.

### Распознавание речи на устройстве

По умолчанию в разделе «Голос» включён режим «На устройстве». Выберите русский или английский язык. Нажмите микрофон, продиктуйте фразу и снова нажмите микрофон. Через 12 секунд запись останавливается автоматически. Фраза вставляется в позицию курсора или заменяет выделенный текст. Для отмены нажмите «Отмена». Проверьте текст и отправьте его вручную.

В этом режиме для распознавания не нужны API-ключ и подключение к интернету. При ошибке запись не передаётся серверу. Если выключить «На устройстве», запись отправляется выбранному серверу распознавания. Отправка готового сообщения в чат зависит от выбранного чат-провайдера.

В комплект входят [whisper.cpp 1.5.4](https://github.com/ggml-org/whisper.cpp/tree/v1.5.4) и [Whisper Tiny Q5_1](https://huggingface.co/ggerganov/whisper.cpp/blob/main/ggml-tiny-q5_1.bin). Движок работает с WAV 16 кГц в фоновой очереди. Для armv7 добавлены таймер Mach и программные преобразования FP16. Размеры рабочих буферов рассчитаны на короткие записи и жадное декодирование без истории. На старых устройствах возможны задержки и нехватка памяти.

### Проверка без устройства

Голосовое ядро и интерфейс распознавания проверяются на компьютере под ASan + UBSan:

```bash
make -C Tools test      # vox_test + stt_test
make -C Tools           # собрать утилиты
Tools/vox_cli "В 2024 году 5% людей" out.wav [скорость] [тон] [форманты]
```

### Планы

1. Измерить скорость и расход памяти на разных моделях iPhone и iPad.
2. Свайп-переименование или ручное редактирование заголовка сессии в истории.

### Автор

**Lime**

- Telegram: [@LimeDeveloper](https://t.me/LimeDeveloper)
- Исходный код: [github.com/Limechik/MintAI](https://github.com/Limechik/MintAI)

---

<a id="en"></a>

## English

A native AI client for 32-bit and 64-bit iPhones and iPads, built with [Theos](https://theos.dev).
Chat with any OpenAI-compatible server, Claude and Gemini, image generation, spoken replies via a built-in speech synthesizer, and an iOS 6-style interface.

- Version 1.2, build 18
- Package / Bundle ID: `com.lime.mintai`
- Author: Lime
- Requires iOS 6.0 or later on `armv7` and iOS 7.0 or later on `arm64`.
- Interface languages: Russian (default) and English

### Features

**Chat**
- Reply streaming is on by default for Claude and OpenAI-compatible chat servers. Press Stop to keep the visible text. Speech starts after a complete reply. Regular JSON replies also work. If a server rejects `stream`, disable Settings → AI → Stream replies.
- Run `make -C Tools test-stream` to test the SSE parser. The repository includes the Whisper model and HTTPS libraries for both architectures. Install Theos and the SDKs separately.
- On iPad, open History and select a conversation on the left to continue it on the right. Below 720 points wide, the list and chat appear one at a time. Tap History to return to the list. Drafts are kept in memory until the app exits.
- Chat includes 8 built-in profiles and 290 offline catalog profiles. Search chat providers by name or address, check the domain, enter that service’s key, choose a model and activate the provider.
- Browsing the catalog works offline. New profiles require HTTPS with a trusted certificate. Some endpoints may be inaccessible from iOS 6. Model access depends on your account. To refresh the catalog, provide a models.dev snapshot in `snapshot.txt`, run `python3 Tools/import_catalog.py snapshot.txt`, review the endpoint changes and rebuild.
- Markdown in messages and replies. [MD4C 0.5.3](https://github.com/mity/md4c/tree/release-0.5.3) and Core Text handle headings, nested lists and quotes, task lists, tables, emphasis and strikethrough. Wide tables and code scroll horizontally. Copy a code block with its own button or use the button below the message to copy the original Markdown.
- Tap a link to see its destination and actions. Standalone HTTPS images support on-demand previews. HTML is shown as text except for `<br>` line breaks. The [parser license](Resources/md4c-LICENSE.txt) ships in the app bundle. Run `make -C Tools test-markdown` to check the chat parser.
- Photos in bubbles just like iOS 6 Messages: the image is clipped to the bubble outline, tail included. This applies to both attached photos and generated images.
- Attach photos via "+" (gallery or camera).
- Custom chat wallpaper (from the gallery or camera).
- The keyboard is dismissed by tapping the feed or by starting to scroll.
- Conversation history: saved automatically; any conversation can be reopened and continued.
- "Instructions" (custom instructions): a shared system prompt for all providers. It is sent as the first message of every request, does not appear in the feed or history, and can be switched off with a toggle without losing the text.

**Images**
- Generation providers: OpenAI (DALL·E), OpenRouter (Image API, default model `google/gemini-2.5-flash-image`), and Custom.
- Images use their own API key, separate from the chat key.

**Voice**
- Chat replies use **VoxSynth** offline, **Fish Audio**, or **ElevenLabs**. VoxSynth offers three voices and three speeds.
- Offline Russian and English dictation with an editable draft.

**Appearance**
- Choose Classic or Material 3 Expressive in Appearance. Dark mode and chat wallpaper work independently of the style. Changes take effect immediately.
- The RU/EN interface language switches on the fly, without a restart.

**Security**
- API keys are stored in the Keychain, not in `NSUserDefaults`.

### Requirements

- [Theos](https://theos.dev) and the `THEOS` environment variable (e.g. `export THEOS=/opt/theos`).
- The `armv7` SDK in `$THEOS/sdks/iPhoneOS6.1.sdk` and the `arm64` SDK in `$THEOS/sdks/iPhoneOS7.1.sdk`.
- A device with a rootful jailbreak. The `iphoneos-arm` package installs the app in `/Applications`.
- A regular `cc` on your computer (macOS/Linux) for desktop tests.

### Build and Install

```bash
export THEOS=/opt/theos
make package            # builds the .deb into ./packages
make package install    # builds and installs onto the device
```

To install over the network or USB, set the device address in the `Makefile` (`THEOS_DEVICE_IP`) or in the environment:

```bash
export THEOS_DEVICE_IP=192.168.0.10
make package install
```

By default, Theos builds both architectures, combines them using `lipo` and signs the app using `ldid`. With only the iOS 6.1 SDK installed, run `make package ARCHS=armv7` for a 32-bit build.

The app is signed with `ldid` using `entitlements.plist` (`application-identifier` and
`keychain-access-groups`, both equal to `com.lime.mintai`). Without the entitlements, the Keychain, and with it the API keys,
do not survive an app restart. If you change the Bundle ID, change it consistently in `control`,
`Resources/Info.plist`, and `entitlements.plist`.

### First Launch

1. Open **Settings → Chat** and choose a provider.
2. Enter the API key (and the server address and model, if needed). For Custom, specify the URL of a server with an OpenAI-compatible API.
3. Go back to **Chat** and start writing. You can also switch the provider with the "Provider" button right in the chat.

### Project Structure

```
MintAI/
├── Makefile, control, entitlements.plist, main.m
├── Resources/                 icons, UI images, Info.plist, en.lproj/Localizable.strings
├── Classes/
│   ├── App/                   AppDelegate, tabs, localization, theme (MATheme)
│   ├── Chat/                  chat screen, cells, photo bubbles, markdown, wallpaper
│   ├── History/               saved conversations
│   ├── Providers/             MAProvider protocol and implementations, image providers, HTTP client, Keychain
│   ├── Settings/              root menu and category screens
│   └── Voice/
│       ├── Vox/               formant speech synthesizer (pure C)
│       └── Stt/               WAV processing, Whisper interface and ObjC wrapper
└── Tools/                     desktop tests and utilities for Vox and Stt
```

### How to Extend

**New chat provider.** Implement the `MAProvider` protocol. If the server is OpenAI-compatible, subclass
`MAOpenAICompatibleProvider`, like DeepSeek, Mistral, and others do. Then register the provider in `MAProviderRegistry`.

**New image provider.** If the server uses a different Image API format, subclass
`MAOpenAICompatibleImageProvider` and override `imagesURLString` and `requestBodyWithPrompt:size:`
(see `MAOpenRouterImageProvider` for an example), then register it in `MAImageProviderRegistry`.

**New interface string.** The translation key is the Russian text itself: `MALocalizedString(@"...")`.
Add the English version to `Resources/en.lproj/Localizable.strings` as a `"русский" = "english";` pair.
If there is no translation, the Russian text is shown.

**New settings screen.** Subclass `MAThemedTableViewController` and wrap cell identifiers of
grouped tables in `MAThemedReuseID()`. A new category on the root screen is a case in
`MASettingsCategory` plus a row in `kAICategories` / `kAppCategories`.

**New theme color.** Add a property to `MATheme` and take the color from there rather than from `UIColor` constants.

### Chat speech

Open **Settings → Voice → Chat speech → Speech engine**. Choose VoxSynth (default), [ElevenLabs](https://elevenlabs.io/docs/api-reference/text-to-speech/convert), or [Fish Audio](https://docs.fish.audio/api-reference/endpoint/openapi-v1/text-to-speech). For cloud speech, enter the API key, optionally change the voice ID and model, and tap **Test speech**. If the same service is configured for calls and the chat key is empty, **Copy call settings** copies all three fields. Later changes remain independent.

Turn off **Read all replies aloud** to hear only replies to dictated messages. Cloud speech sends cleaned reply text to the selected service, even in incognito mode. Playback and voice tests use API credits. Tap the red microphone to stop playback. A request that has already reached the service may still be billed.

### Local speech synthesis (VoxSynth)

VoxSynth is my formant synthesizer for Russian speech. The core lives in `Classes/Voice/Vox`
(`FormantCore`, `Phonemes`, `Stress`), with the `MAVoxCore` wrapper on top of it, which adds:

- digits to words ("2024" → "две тысячи двадцать четыре", "5%" → "пять процентов", "3,5" → "три запятая пять"), always in the nominative case and masculine gender;
- Latin text via Russian transliteration ("GPT4" → "гпт четыре"); this is not an English synthesizer;
- splitting text into sentences, with intonation applied per sentence;
- voices = pitch + formant scaling, with voice loudness equalized (around −20 dBFS);
- speed 140 / 170 / 210 = `speed` 0.82 / 1.0 / 1.24.

Playback: in-memory WAV → `AVAudioPlayer`; the chunk queue and cancellation live in `MAVoiceService`.

Known limitations: the stress dictionary is small (~300 word forms; everything else is stressed "on the last vowel"),
homographs are not distinguished, there is no question intonation, and abbreviations are not expanded.
The dictionary can be extended in `Classes/Voice/Vox/Stress.c`. What the wrapper adds compared to the bare core, and why
the AudioQueue-based player from the original VoxSynth source is not used, is described in `Classes/Voice/Vox/README-Vox.md`.

### Voice calls

Choose **+ → Voice call** in chat. Tap the microphone or wave to begin. Speak for up to 12 seconds per turn. A pause submits your words to the current chat model. Listening resumes after playback. Tap the wave to finish a question early or interrupt a reply. Pause stops the current turn. The red phone ends the call.

The sliders open **Settings → Voice**. Choose recognition, language, chat model, sensitivity, pause duration and voice. VoxSynth speaks Russian locally. Fish Audio and ElevenLabs each have their own API key, voice ID and model. Previewing a cloud voice uses API credits.

Local Whisper keeps audio on the device. Server transcription sends audio to the configured endpoint. The chat model receives the transcript and chat context. Cloud speech services receive reply text. Completed exchanges follow the current chat’s history and incognito preferences. Cancelling cannot recall data already sent.

### On-Device Speech Recognition

On-device dictation is enabled by default in Voice settings. Choose Russian or English, tap the microphone to start and tap again to finish. Recording stops after 12 seconds. Dictation inserts text at the cursor or replaces a selection. Review the draft before sending it. Tap Cancel to keep your original draft.

Local transcription uses the bundled multilingual Whisper Tiny Q5_1 model and whisper.cpp 1.5.4. No API key, network or separate download is required. There is no automatic server fallback. Turning off On device sends audio to the configured transcription service. Sending a chat message still uses the selected chat provider. Older devices can be slow or run low on memory.

### Testing Without a Device

The voice core and the recognition interface are tested on a computer under ASan + UBSan:

```bash
make -C Tools test      # vox_test + stt_test
make -C Tools           # build the utilities
Tools/vox_cli "В 2024 году 5% людей" out.wav [speed] [pitch] [formants]
```

### Roadmap

1. Benchmark latency and memory use on different iPhone and iPad models.
2. Swipe-to-rename or manual editing of a session title in the history.

### Author

**Lime**

- Telegram: [@LimeDeveloper](https://t.me/LimeDeveloper)
- Source code: [github.com/Limechik/MintAI](https://github.com/Limechik/MintAI)
