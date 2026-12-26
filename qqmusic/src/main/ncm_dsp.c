#include "ncm_dsp.h"
#include "ncm_output.h"
#include <math.h>
#include <string.h>
static const float hz[NCM_EQ_BANDS]={240,420,630,740,1000,1250,2500,2800,4300};
static const float q[NCM_EQ_BANDS]={1.4f,1.05f,1.6f,3.5f,1.35f,2.25f,1.45f,3.8f,1};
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
  for(int i=0;i<NCM_EQ_BANDS;i++)
    setup(&d->eq[i],rate,hz[i],s->gain10[i]*0.1f,0,q[i]);
  setup(&d->hpf,rate,s->hpf_hz,0,1,BUTTERWORTH_Q);
  d->mix=s->bass?clip(s->mix1000*0.001f,0,0.25f):0;
  d->drive=clip(s->drive1000*0.001f,1,4);
  /* Above ~10 dB EQ boost, leave some of the peak handling to the
   * split limiter instead of cancelling each extra dB across all bands. */
  float peak=peak_gain(d);
  /* Stronger low EQ should not starve the harmonic generator. The
   * output limiter still receives both paths at their actual levels. */
  d->bass_headroom=1.0f/((peak>3.2f?3.2f:peak)*(1+2*d->mix));
  if(peak>3.2f)peak=3.2f+(peak-3.2f)*0.35f;
  d->headroom=1.0f/(peak*(1+2*d->mix));
  if(d->mix>0){
    setup(&d->extract_hp,rate,s->low_hz,0,1,BUTTERWORTH_Q);
    /* Fourth-order Butterworth isolation before nonlinear excitation.
     * Attenuate vocal leakage and its intermodulation with the bass. */
    setup(&d->extract_lp,rate,s->high_hz,0,2,0.5411961f);
    setup(&d->extract_lp2,rate,s->high_hz,0,2,1.3065630f);
    /* LR8: cascade two fourth-order Butterworth sections on each side.
     * Default 80-200 Hz extraction splits at 130 Hz. Follow custom ranges. */
    float split=s->low_hz+(s->high_hz-s->low_hz)*(5.0f/12.0f);
    for(int i=0;i<4;i++){
      float quality=(i&1)?1.3065630f:0.5411961f;
      setup(&d->split_lp[i],rate,split,0,2,quality);
      setup(&d->split_hp[i],rate,split,0,1,quality);
    }
    setup(&d->output_hp,rate,s->out_low_hz,0,1,BUTTERWORTH_Q);
    setup(&d->output_lp,rate,s->out_high_hz,0,2,BUTTERWORTH_Q);
  }
}
void ncm_dsp_volume(ncm_dsp *d,uint32_t volume) {
  float scale=ncm_bass_scale(volume);
  if(scale==d->bass_scale)return;
  d->bass_scale=scale;
  const ncm_effects *s=&d->settings;
  if(s->bass)d->mix=clip(s->mix1000*0.001f,0,0.25f)*scale;
  /* Keep 420 Hz intact. Ease 240 Hz down by up to 2.5 dB above 80. */
  if(s->gain10[0]>0){
    float cut=volume>80?(volume-80)*0.125f:0;
    float db=s->gain10[0]*0.1f-cut;
    setup(&d->eq[0],d->rate,hz[0],db>0?db:0,0,q[0]);
  }
}
static inline float excite(float x){
  x=clip(x,-1,1);
  return fabsf(x)*1.2f+x*x*x*3.2f;
}
float ncm_dsp_sample(ncm_dsp *d,float x,float *virtual_bass){
  float bass=0;
  if(d->mix>0){
    float band=run(&d->extract_lp,run(&d->extract_hp,x*d->bass_headroom));
    float lo=run(&d->extract_lp2,band),hi=lo;
    for(int i=0;i<4;i++){
      lo=run(&d->split_lp[i],lo);
      hi=run(&d->split_hp[i],hi);
    }
    /* Excite separately so tones in different bands mix less. */
    float harmonics=excite(lo*d->drive)+excite(hi*d->drive);
    bass=run(&d->output_lp,run(&d->output_hp,harmonics))*d->mix;
  }
  float y=run(&d->hpf,x*d->headroom);
  for(int i=0;i<NCM_EQ_BANDS;i++)y=run(&d->eq[i],y);
  *virtual_bass=bass;
  return y;
}

#define CEILING 0.995f
static inline float smaller(float a,float b){return a<b?a:b;}

void ncm_output_init(ncm_output *o,uint32_t rate){
  memset(o,0,sizeof(*o));
  setup(&o->highpass,rate,480,0,1,BUTTERWORTH_Q);
  o->mid_end=o->bass_end=o->mid_min=o->bass_min=1;
  o->release=NCM_LIMIT_BLOCK/(0.080f*rate+NCM_LIMIT_BLOCK);
  o->bass_release=NCM_LIMIT_BLOCK/(0.045f*rate+NCM_LIMIT_BLOCK);
  o->rate=rate;
  o->sample_ms=1000.0f/rate;
  float block_ms=NCM_LIMIT_BLOCK*o->sample_ms;
  o->fast_k=1-expf(-block_ms/3.0f);
  o->slow_k=1-expf(-block_ms/50.0f);
  o->age_ms=120;
  for(int i=0;i<4;i++)o->blocks[i].mid_target=o->blocks[i].bass_target=1;
}

/* Shape only the existing low branch, before computing its safe gain.
 * A loud onset gets contrast from the shorter tail without extra boost. */
static void shape_bass(ncm_output *o,ncm_output_block *b,const ncm_output_block *next,
                       float low,float mid,float raw){
  o->fast+=(low-o->fast)*o->fast_k;
  o->slow+=(low-o->slow)*o->slow_k;
  if(o->age_ms>=120 && raw>0.04f && o->fast>0.04f && o->fast>1.8f*o->slow && low>0.6f*mid){
    o->age_ms=0;
    o->attack_gain=0.1885f;
    o->transients++;
  }
  if(o->age_ms>=120)return;
  float start=o->attack_gain;
  if(o->age_ms<15 && o->attack_gain>0){
    /* The next block still holds the full mix. A quiet first sample must
     * not cause a boost on a loud hit that peaks a few ms later. */
    for(int i=0;i<NCM_LIMIT_BLOCK;i++)
      if(fabsf(next->bass[i])>raw)raw=fabsf(next->bass[i]);
    o->attack_gain=smaller(o->attack_gain,0.1885f*clip((0.95f-raw)/0.15f,0,1));
  }
  if(o->age_ms==0)start=o->attack_gain;
  const float step=(o->attack_gain-start)/NCM_LIMIT_BLOCK;
  const float cut=0.1586f; /* -1.5 dB */
  for(int i=0;i<NCM_LIMIT_BLOCK;i++){
    float ms=o->age_ms+i*o->sample_ms;
    if(ms>=105)break;
    float boost=start+i*step,delta;
    if(ms<3)delta=boost*(ms/3);
    else if(ms<15)delta=boost;
    else if(ms<30)delta=boost-(boost+cut)*((ms-15)/15);
    else if(ms<65)delta=-cut;
    else delta=-cut*((105-ms)/40);
    b->bass[i]*=1+delta;
  }
  o->age_ms+=NCM_LIMIT_BLOCK*o->sample_ms;
}

static void prepare(ncm_output *o){
  unsigned w=o->write_block;
  ncm_output_block *next=&o->blocks[w],*b=&o->blocks[(w+3)%4],*prev=&o->blocks[(w+2)%4];
  o->write_block=(w+1)%4;
  if(o->ready<3)o->ready++;
  if(o->ready==1)return;
  /* Run the 480 Hz high-pass backwards too, warming up on the next block.
   * Subtraction leaves the physical lows AND virtual harmonics in bass.
   * At unity gains recombination recovers the original waveform exactly. */
  ncm_biquad reverse=o->highpass;
  reverse.z1=reverse.z2=0;
  for(int i=NCM_LIMIT_BLOCK-1;i>=0;i--)run(&reverse,next->mid[i]);
  float peak=0,low_peak=0,raw_peak=0;
  for(int i=NCM_LIMIT_BLOCK-1;i>=0;i--){
    float mid=run(&reverse,b->mid[i]);
    b->mid[i]=mid;
    if(fabsf(b->bass[i])>raw_peak)raw_peak=fabsf(b->bass[i]);
    b->bass[i]-=mid;
    if(fabsf(b->bass[i])>low_peak)low_peak=fabsf(b->bass[i]);
    if(fabsf(mid)>peak)peak=fabsf(mid);
  }
  shape_bass(o,b,next,low_peak,peak,raw_peak);
  /* Only a mid/high overload can attenuate the vocal band. Give the
   * bass whatever peak margin is left, without relying on cancellation. */
  float mg=peak>CEILING?CEILING/peak:1;
  mg=smaller(mg,prev->mid_target+(1-prev->mid_target)*o->release);
  float bg=prev->bass_target+(1-prev->bass_target)*o->bass_release;
  for(int i=0;i<NCM_LIMIT_BLOCK;i++){
    float bass=b->bass[i],a=fabsf(bass);
    float aligned=bass>0?b->mid[i]*mg:-b->mid[i]*mg;
    float room=CEILING-(aligned>0?aligned:0);
    if(a*bg>room && a>0)bg=room>0?room/a:0;
  }
  b->mid_target=mg;b->bass_target=bg;
  /* Both endpoints are safe for the entire block about to play. */
  o->mid_start=o->mid_end;o->bass_start=o->bass_end;
  o->mid_end=smaller(prev->mid_target,mg);
  o->bass_end=smaller(prev->bass_target,bg);
}

/* HT517 GAIN/CH=VDD, nominal 4 ohms. Assume 8.3 dBV RMS for a 0 dBFS
 * sine. Scale the final sample mean square by 2*10^(8.3/10)*1000/4.
 * An ideal linear estimate, with no sensing of supply or speaker current. */
static inline float power_mw(float energy,uint32_t count){
  return energy*(3380.415f/(32768.0f*32768.0f))/count;
}

static inline void meter(ncm_output *o,int16_t sample,float in,float mg,float bg){
  o->mid_min=smaller(o->mid_min,mg);o->bass_min=smaller(o->bass_min,bg);
  if(fabsf(in)>o->in_peak)o->in_peak=fabsf(in);
  if(fabsf((float)sample)>o->out_peak)o->out_peak=fabsf((float)sample);
  o->energy+=(float)((int32_t)sample*sample);
  o->count++;
  /* Exactly 100 windows per second, including 11025/22050 Hz inputs. */
  o->clock+=100;
  if(o->clock<o->rate)return;
  o->clock-=o->rate;
  float mw=power_mw(o->energy,o->count);
  /* Nearest-rank P95 of 100 values is the sixth largest. */
  for(int i=0;i<6;i++){
    if(mw>o->top_mw[i]){
      float prev=o->top_mw[i];o->top_mw[i]=mw;mw=prev;
    }
  }
  o->tenth_energy+=o->energy;o->tenth_count+=o->count;
  o->count=0;o->energy=0;
  if(++o->slices%10)return;
  mw=power_mw(o->tenth_energy,o->tenth_count);
  if(mw>o->peak100_mw)o->peak100_mw=mw;
  o->second_energy+=o->tenth_energy;o->tenth_energy=0;o->tenth_count=0;
  if(o->slices<100)return;
  o->mean_mw=(uint32_t)(power_mw(o->second_energy,o->rate)+0.5f);
  o->max100_mw=(uint32_t)(o->peak100_mw+0.5f);
  o->p95_mw=(uint32_t)(o->top_mw[5]+0.5f);
  o->max10_mw=(uint32_t)(o->top_mw[0]+0.5f);
  o->in_peak_pct=(uint32_t)(100*o->in_peak+0.5f);
  o->out_peak_permille=(uint32_t)(1000*o->out_peak/32768+0.5f);
  o->mid_permille=(uint32_t)(1000*o->mid_min+0.5f);
  o->bass_permille=(uint32_t)(1000*o->bass_min+0.5f);
  o->slices=0;o->second_energy=o->peak100_mw=o->in_peak=o->out_peak=0;
  memset(o->top_mw,0,sizeof(o->top_mw));
  o->mid_min=o->bass_min=1;
  o->seconds++;
}

int16_t ncm_output_sample(ncm_output *o,float main,float virtual_bass,float volume){
  unsigned p=o->position;
  ncm_output_block *w=&o->blocks[o->write_block];
  w->mid[p]=run(&o->highpass,main*volume);
  w->bass[p]=(main+virtual_bass)*volume;
  int16_t sample=0;
  if(o->ready==3){
    ncm_output_block *b=&o->blocks[(o->write_block+1)%4];
    float t=(p+1)*(1.0f/NCM_LIMIT_BLOCK);
    float mg=o->mid_start+(o->mid_end-o->mid_start)*t;
    float bg=o->bass_start+(o->bass_end-o->bass_start)*t;
    float y=b->mid[p]*mg+b->bass[p]*bg;
    if(mg<0.9999f && fabsf(b->mid[p])>0.000001f)o->limited++;
    if(bg<0.9999f && fabsf(b->bass[p])>0.000001f)o->bass_limited++;
    if(fabsf(y)>=1.0f){y=clip(y,-1.0f,1.0f);o->clipped++;}
    sample=(int16_t)(y*32767.0f);
    meter(o,sample,b->mid[p]+b->bass[p],mg,bg);
  }
  if(++o->position==NCM_LIMIT_BLOCK){o->position=0;prepare(o);}
  return sample;
}
