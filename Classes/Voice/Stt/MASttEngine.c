#include "MASttEngine.h"
#include "whisper.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

struct MASttEngine {
	struct whisper_context *context;
	const char *language;
};

int MASttEngineSampleRate(void) { return WHISPER_SAMPLE_RATE; }
int MASttEngineMaxSeconds(void) { return 12; }

MASttEngine *MASttEngineLoad(const char *path, MASttStatus *status) {
	MASttStatus ignored;
	if (!status) status = &ignored;
	FILE *file = path && *path ? fopen(path, "rb") : NULL;
	if (!file) { *status = MASTT_ERR_NO_MODEL; return NULL; }
	// Only the bundled multilingual Tiny Q5_1 fits the mobile memory budget.
	uint32_t magic = 0;
	int valid = fread(&magic, sizeof magic, 1, file) == 1 && magic == 0x67676d6c &&
	            fseek(file, 0, SEEK_END) == 0 && ftell(file) == 32152673L;
	fclose(file);
	if (!valid) { *status = MASTT_ERR_BAD_MODEL; return NULL; }

	MASttEngine *engine = calloc(1, sizeof *engine);
	if (!engine) { *status = MASTT_ERR_MEMORY; return NULL; }
	struct whisper_context_params config = whisper_context_default_params();
	config.use_gpu = false;
	engine->context = whisper_init_from_file_with_params(path, config);
	if (!engine->context) { free(engine); *status = MASTT_ERR_BAD_MODEL; return NULL; }
	engine->language = "ru";
	*status = MASTT_OK;
	return engine;
}

void MASttEngineSetLanguage(MASttEngine *engine, const char *language) {
	if (engine) engine->language = language && !strcmp(language, "en") ? "en" : "ru";
}

void MASttEngineFree(MASttEngine *engine) {
	if (!engine) return;
	whisper_free(engine->context);
	free(engine);
}

static bool cancelled(void *flag) {
	return flag && __atomic_load_n((const volatile int *)flag, __ATOMIC_RELAXED);
}

MASttStatus MASttEngineTranscribe(MASttEngine *engine,
                                  const float *samples, size_t count, int sampleRate,
                                  const volatile int *cancel,
                                  char *outText, size_t capacity) {
	if (!outText || !capacity) return MASTT_ERR_BAD_INPUT;
	outText[0] = '\0';
	if (!engine || !samples || sampleRate != WHISPER_SAMPLE_RATE ||
	    count > (size_t)MASttEngineMaxSeconds() * sampleRate) return MASTT_ERR_BAD_INPUT;
	if (cancelled((void *)cancel)) return MASTT_ERR_CANCELLED;
	if (count < (size_t)sampleRate / 2) return MASTT_ERR_NO_SPEECH;
	double energy = 0;
	for (size_t i = 0; i < count; ++i) energy += samples[i] * samples[i];
	if (energy < 1e-6 * count) return MASTT_ERR_NO_SPEECH;

	struct whisper_full_params p = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
	p.language = engine->language;
	p.n_threads = sysconf(_SC_NPROCESSORS_ONLN) > 1 ? 2 : 1;
	p.no_context = true;
	p.n_max_text_ctx = 0;
	p.single_segment = false;
	p.no_timestamps = false;
	p.print_progress = p.print_realtime = p.print_timestamps = false;
	p.greedy.best_of = 1;
	p.temperature_inc = 0;
	p.max_tokens = 100;
	p.audio_ctx = 750;
	p.abort_callback = cancelled;
	p.abort_callback_user_data = (void *)cancel;
	int result = whisper_full(engine->context, p, samples, (int)count);
	if (cancelled((void *)cancel)) return MASTT_ERR_CANCELLED;
	if (result != 0) return MASTT_ERR_DECODE;
	size_t used = 0;
	for (int i = 0; i < whisper_full_n_segments(engine->context); ++i) {
		const char *segment = whisper_full_get_segment_text(engine->context, i);
		size_t length = strlen(segment);
		if (length >= capacity - used) return MASTT_ERR_BAD_INPUT;
		memcpy(outText + used, segment, length + 1);
		used += length;
	}
	return used ? MASTT_OK : MASTT_ERR_NO_SPEECH;
}
