// ARMv7 without hardware half conversion needs these compiler runtime calls.
// Select ggml's portable conversions for this translation unit only.
#if defined(__arm__) && !defined(__aarch64__)
#undef __ARM_NEON
#include "ggml-impl.h"
float __extendhfsf2(uint16_t bits) { return ggml_compute_fp16_to_fp32(bits); }
uint16_t __truncsfhf2(float value) { return ggml_compute_fp32_to_fp16(value); }
#endif
