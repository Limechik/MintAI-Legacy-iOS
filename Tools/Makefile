# Десктопная сборка голосового ядра для проверки (не часть Theos-сборки приложения).
VOX = ../Classes/Voice/Vox
SRC = $(VOX)/MAVoxCore.c $(VOX)/FormantCore.c $(VOX)/Phonemes.c $(VOX)/Stress.c
CFLAGS = -O2 -std=gnu99 -Wall -Wextra -Wno-unknown-pragmas -I$(VOX)
STT = ../Classes/Voice/Stt
STT_SRC = $(STT)/MAFbank.c $(STT)/MAWav.c $(STT)/MASttEngine.c
WHISPER = ../Vendor/whisper
WOBJ = ggml.o ggml-alloc.o ggml-backend.o ggml-quants.o whisper.o
%.o: $(WHISPER)/%.c
	cc -O3 -DNDEBUG -D_GNU_SOURCE -std=gnu11 -c $< -o $@
whisper.o: $(WHISPER)/whisper.cpp
	c++ -O3 -DNDEBUG -std=c++14 -c $< -o $@
.DEFAULT_GOAL := all

all: vox_cli vox_test stt_test
vox_cli: vox_cli.c $(SRC)
	cc $(CFLAGS) -o $@ vox_cli.c $(SRC) -lm
vox_test: vox_test.c $(SRC)
	cc $(CFLAGS) -fsanitize=address,undefined -fno-sanitize-recover=undefined -g -o $@ vox_test.c $(SRC) -lm
stt_test: stt_test.c $(STT_SRC) $(WOBJ)
	cc $(CFLAGS) -I$(STT) -I$(WHISPER) -fsanitize=address,undefined -fno-sanitize-recover=undefined -g -o $@ stt_test.c $(STT_SRC) $(WOBJ) -lstdc++ -pthread -lm
call_test: call_test.c ../Classes/Voice/MACallGate.h ../Classes/Voice/MAWaveShape.h
	cc $(CFLAGS) -I../Classes/Voice -fsanitize=address,undefined -o $@ $< -lm
.PHONY: test-layout
test-layout:
	cc $(CFLAGS) layout_test.c -DMA_TEST_FLOAT -o layout_test32 -lm
	cc $(CFLAGS) layout_test.c -o layout_test64 -lm
	./layout_test32
	./layout_test64
MD4C = ../Vendor/md4c
.PHONY: test-markdown
test-markdown:
	cc $(CFLAGS) -I$(MD4C) -fsanitize=address,undefined -fno-sanitize-recover=undefined -o markdown_test markdown_test.c $(MD4C)/md4c.c $(MD4C)/entity.c
	./markdown_test
.PHONY: test-stream
test-stream:
	cc $(CFLAGS) -fsanitize=address,undefined -fno-sanitize-recover=undefined -o stream_test stream_test.c ../Classes/Providers/MAEventStream.c
	./stream_test
test: vox_test stt_test call_test test-layout test-markdown test-stream
	./vox_test
	./stt_test
	./call_test
clean:
	rm -f vox_cli vox_test stt_test call_test layout_test32 layout_test64 markdown_test stream_test $(WOBJ) *.wav
