#pragma once
#include <stdint.h>

/* Volume tier for virtual bass and the two low EQ bands. */
static inline float ncm_bass_scale(uint32_t volume) {
  return volume <= 60 ? 1.0f : volume <= 80 ? 0.75f : 0.5f;
}
static inline float ncm_output_gain(uint32_t volume) {
  return (32767.0f * 5.5f) * volume * 0.01f;
}
static inline int16_t ncm_output_sample(float sample, float gain, uint32_t *clipped) {
  float amplified = sample * gain;
  if (amplified > 32112.0f) { amplified = 32112.0f; ++*clipped; }
  if (amplified < -32112.0f) { amplified = -32112.0f; ++*clipped; }
  return (int16_t)amplified;
}
