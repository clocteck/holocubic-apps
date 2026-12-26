#pragma once
#include <stdint.h>

/* Volume tier for virtual bass and the two low EQ bands. */
static inline float ncm_bass_scale(uint32_t volume) {
  /* Keep the full blend through 80, then taper to 95% at 100. */
  return volume<=80 ? 1.0f : 1.0f-(volume-80)*0.0025f;
}
static inline float ncm_output_gain(uint32_t volume) {
  /* Leave 0-40 and full scale unchanged. Up to six extra points at 60-80. */
  float lift=volume<=40?0:volume<60?(volume-40)*0.3f:volume<=80?6:(100-volume)*0.3f;
  return 6.5f * (volume+lift) * 0.01f;
}

#include "ncm_dsp.h"
/* One block for the reverse crossover, one for gain interpolation, one
 * being played. All four buffers including input live in Music (PSRAM). */
#define NCM_LIMIT_BLOCK 128
#define NCM_OUTPUT_DELAY (3*NCM_LIMIT_BLOCK)
typedef struct {
  float mid[NCM_LIMIT_BLOCK],bass[NCM_LIMIT_BLOCK];
  float mid_target,bass_target;
} ncm_output_block;
typedef struct {
  ncm_output_block blocks[4];
  ncm_biquad highpass;
  unsigned write_block,position,ready;
  float mid_start,mid_end,bass_start,bass_end,release,bass_release;
  uint32_t clipped,limited,bass_limited,transients;
  float fast,slow,fast_k,slow_k,age_ms,sample_ms,attack_gain;
  /* Last complete second of mono PCM. */
  uint32_t rate,clock,count,slices,tenth_count,seconds;
  float energy,tenth_energy,second_energy,top_mw[6],peak100_mw;
  float mid_min,bass_min,in_peak,out_peak;
  uint32_t mean_mw,max100_mw,p95_mw,max10_mw;
  uint32_t mid_permille,bass_permille,in_peak_pct,out_peak_permille;
} ncm_output;
void ncm_output_init(ncm_output *o,uint32_t rate);
int16_t ncm_output_sample(ncm_output *o,float main,float virtual_bass,float volume);
