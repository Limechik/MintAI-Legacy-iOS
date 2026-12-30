#ifndef MA_WAVE_SHAPE_H
#define MA_WAVE_SHAPE_H
#include <math.h>

// Two crossing ribbons. u and strand are normalized to 0…1.
static inline float MAWaveShape(float u, float strand, float phase) {
	float x = u * 2.f - 1.f;
	float window = (1.f - x*x);
	float a = 0.63f * sinf(6.7f*x - phase + 1.8f*strand);
	float b = 0.30f * sinf(11.9f*x + 0.75f*phase - 2.4f*strand);
	float c = 0.14f * cosf(4.1f*x + 1.25f*phase + 4.7f*strand);
	return window*window*(a + b + c);
}
#endif
