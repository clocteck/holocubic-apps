#include "ncm_dsp.h"
#include "ncm_output.h"
#include <math.h>
#include <string.h>
static const float hz[NCM_EQ_BANDS]={220,420,630,1000,1250,2500,4300};
static const float q[NCM_EQ_BANDS]={1,1,1.6f,1,1.8f,1,1};
#define BUTTERWORTH_Q 0.70710678f
static float clip(float x,float a,float b){return x<a?a:x>b?b:x;}
static void setup(ncm_biquad *b,float rate,float hz,float db,int kind,float quality) {
  memset(b,0,sizeof(*b));
  if(hz<=0 || (kind==0 && db==0)) return;
  float w=6.283185307179586f*clip(hz,10,rate*0.45f)/rate;
  float c=cosf(w), a=sinf(w)/(2*quality), den;
  if(kind==0) {
    float A=powf(10,db/40); den=1+a/A;
    b->b0=(1+a*A)/den;b->b1=-2*c/den;b->b2=(1-a*A)/den;
    b->a1=b->b1;b->a2=(1-a/A)/den;
  } else {
    den=1+a;float n=kind==1?(1+c):(1-c);
    b->b0=n/(2*den);b->b1=(kind==1?-n:n)/den;b->b2=b->b0;
    b->a1=-2*c/den;b->a2=(1-a)/den;
  }
  b->active=1;
}
static inline float run(ncm_biquad *b,float x){
  if(!b->active)return x;
  float y=b->b0*x+b->z1;
  b->z1=b->b1*x-b->a1*y+b->z2;b->z2=b->b2*x-b->a2*y;
  return y;
}
/* Squared magnitude of the installed biquad at z = cos(w) + i*sin(w). */
static float response2(const ncm_biquad *b,float c,float s) {
  if(!b->active)return 1;
  float nr=(b->b0+b->b2)*c+b->b1, ni=(b->b0-b->b2)*s;
  float dr=(1+b->a2)*c+b->a1, di=(1-b->a2)*s;
  return (nr*nr+ni*ni)/(dr*dr+di*di);
}
static float peak_gain(const ncm_dsp *d) {
  /* 1/24 octave grid, once per configuration. Never normalize cuts upward.
   * The unattenuated low bands give the worst case across all volume tiers. */
  float peak2=1;
  for(float f=20; f<d->rate*0.5f; f*=1.02930224f){
    float w=6.283185307179586f*f/d->rate, c=cosf(w), s=sinf(w);
    float power=response2(&d->hpf,c,s);
    for(int i=0;i<NCM_EQ_BANDS;i++)power*=response2(&d->eq[i],c,s);
    if(power>peak2)peak2=power;
  }
  return peak2>1 ? sqrtf(peak2)*1.005f : 1;
}
void ncm_dsp_configure(ncm_dsp *d,const ncm_effects *s,uint32_t rate) {
  memset(d,0,sizeof(*d));d->settings=*s;d->rate=rate;
  d->bass_scale=1.0f;
  d->limiter=1.0f;d->ceiling=0.98f;d->release=1.0f/(0.080f*rate);
  for(int i=0;i<NCM_EQ_BANDS;i++)
    setup(&d->eq[i],rate,hz[i],s->gain10[i]*0.1f,0,q[i]);
  setup(&d->hpf,rate,s->hpf_hz,0,1,BUTTERWORTH_Q);
  d->mix=s->bass?clip(s->mix1000*0.001f,0,0.25f):0;
  d->drive=clip(s->drive1000*0.001f,1,4);
  /* The nonlinear bass path needs its own margin, separate from the EQ. */
  d->headroom=1.0f/(peak_gain(d)*(1+2*d->mix));
  if(d->mix>0){
    setup(&d->extract_hp,rate,s->low_hz,0,1,BUTTERWORTH_Q);
    setup(&d->extract_lp,rate,s->high_hz,0,2,BUTTERWORTH_Q);
    setup(&d->output_hp,rate,s->out_low_hz,0,1,BUTTERWORTH_Q);
    setup(&d->output_lp,rate,s->out_high_hz,0,2,BUTTERWORTH_Q);
  }
}
void ncm_dsp_volume(ncm_dsp *d,uint32_t volume) {
  /* Anticipate the final 5.5x output stage even within one volume tier. */
  float gain=ncm_output_gain(volume);
  d->ceiling=gain>32767.0f ? 32111.0f/gain : 0.98f;
  float scale=ncm_bass_scale(volume);
  if(scale==d->bass_scale)return;
  d->bass_scale=scale;
  const ncm_effects *s=&d->settings;
  if(s->bass)d->mix=clip(s->mix1000*0.001f,0,0.25f)*scale;
  float cut=(1.0f-scale)*8.0f; /* 0, 2, 4 dB */
  for(int i=0;i<2;i++){
    if(s->gain10[i]<=0)continue;
    float db=s->gain10[i]*0.1f-cut;
    setup(&d->eq[i],d->rate,hz[i],db>0?db:0,0,q[i]);
  }
}
float ncm_dsp_sample(ncm_dsp *d,float x){
  x*=d->headroom;float bass=0;
  if(d->mix>0){
    float low=clip(run(&d->extract_lp,run(&d->extract_hp,x))*d->drive,-1,1);
    /* Rectification + cubic harmonics; no per-sample transcendentals. */
    bass=run(&d->output_lp,run(&d->output_hp,fabsf(low)*1.2f+low*low*low*3.2f))*d->mix;
  }
  float y=run(&d->hpf,x);
  for(int i=0;i<NCM_EQ_BANDS;i++)y=run(&d->eq[i],y);
  y+=bass;
  /* Instant attack, 80 ms release. The int16 clamp remains a final guard. */
  float g=d->limiter+(1.0f-d->limiter)*d->release;
  if(fabsf(y)*g>d->ceiling){
    g=d->ceiling/fabsf(y);
    d->limited++;
  }
  d->limiter=g;
  return y*g;
}
