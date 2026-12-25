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
  for(int i=0;i<length;i++){
    float y=ncm_dsp_sample(&d,input[i]);
    output[i]=ncm_output_sample(y,gain,&d.clipped)/32767.0f;
  }
  stats[0]=d.clipped;stats[1]=d.limited;
}
