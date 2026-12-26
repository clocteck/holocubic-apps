/* Host-only bridge: compile the production DSP/output code, not a simulation. */
#include "ncm_dsp.h"
#include "ncm_output.h"
#include <stdlib.h>
#ifdef _WIN32
#define API __declspec(dllexport)
#else
#define API
#endif
API void process(const float *input,float *output,int length,int rate,
                 const ncm_effects *settings,int volume,uint32_t *stats){
  ncm_dsp d={0};
  ncm_dsp_configure(&d,settings,rate);
  ncm_dsp_volume(&d,volume);
  float gain=ncm_output_gain(volume);
  ncm_output o;
  ncm_output_init(&o,rate);
  for(int i=0;i<length+NCM_OUTPUT_DELAY;i++){
    float bass=0,main=0;
    if(i<length)main=ncm_dsp_sample(&d,input[i],&bass);
    int16_t sample=ncm_output_sample(&o,main,bass,gain);
    if(i>=NCM_OUTPUT_DELAY)output[i-NCM_OUTPUT_DELAY]=sample/32767.0f;
  }
  stats[0]=o.clipped;stats[1]=o.limited;stats[2]=o.bass_limited;
  stats[3]=o.mean_mw;stats[4]=o.max100_mw;stats[5]=o.seconds;
  stats[6]=o.p95_mw;stats[7]=o.max10_mw;
  stats[8]=o.in_peak_pct;stats[9]=o.out_peak_permille;stats[10]=o.transients;
}
