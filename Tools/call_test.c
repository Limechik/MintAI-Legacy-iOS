#include "MACallGate.h"
#include "MAWaveShape.h"
#include <assert.h>
#include <stdio.h>

static MAGateAction tick(MACallGate *gate, int frame, float level, double silence) {
	return MACallGateStep(gate, frame / 30., level, .32f, silence, 12.);
}

int main(void) {
	MACallGate g = {0};
	for (int i=1; i<240; ++i) assert(tick(&g,i,i==123 ? .9f : .07f,1.1) == MAListen);
	assert(tick(&g,240,0,1.1) == MARestart); // Silence and a short click.
	double pauses[] = {.65,1.1,1.8};
	for (int n=0; n<3; n++) {
		g = (MACallGate){0};
		for (int i=1; i<=60; i++) {
			float level = i>20 && i<32 ? .1f : .7f;
			assert(tick(&g,i,level,pauses[n]) == MAListen);
		}
		assert(g.active);
		int i = 61;
		while (i<130 && tick(&g,i,0,pauses[n]) == MAListen) i++;
		assert(fabs(i/30.-2.-pauses[n]) < .04);
	}
	g = (MACallGate){0};
	for (int i=1; i<=347; ++i) assert(tick(&g,i,.8f,1.1) == MAListen);
	assert(tick(&g,348,.8f,1.1) == MARecognize);
	g = (MACallGate){0};
	for (int i=1; i<=240; i++) assert(tick(&g,i,i>225 ? .7f : 0,1.1) == MAListen);
	assert(g.active);
	for (int t=0; t<100; t++) for (int line=0; line<16; line++) {
		for (int x=0; x<=80; x++) {
			float shape = MAWaveShape(x/80.f,line/15.f,t*.13f);
			assert(isfinite(shape) && fabsf(shape) < 1.1f);
			if (x==0 || x==80) assert(shape==0);
		}
	}
	puts("Voice activity, pauses, recording limit and wave geometry OK");
	return 0;
}
