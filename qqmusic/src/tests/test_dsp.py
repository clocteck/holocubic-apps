"""Native float32 DSP regression: VS 2022 + numpy on Windows, cc elsewhere."""
import ctypes as C
import math
import os
from pathlib import Path
import subprocess
import unittest
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/dsp-test'
VCVARS = Path(r'C:\Program Files\Microsoft Visual Studio\2022\Professional\VC\Auxiliary\Build\vcvars64.bat')

class Effects(C.Structure):
    _fields_ = [('gain10', C.c_int*9)] + [(n,C.c_int) for n in
        ('hpf_hz','bass','mix1000','drive1000','low_hz','high_hz','out_low_hz','out_high_hz')]

def effective(v):
    return v+max(0,min((v-40)*.3,6,(100-v)*.3))

def settings(bass=True):
    return Effects((C.c_int*9)(105,100,15,-20,-54,-48,-24,-36,-39),180,int(bass),
                   240,3700,80,200,180,620)

def compile_native():
    BUILD.mkdir(parents=True,exist_ok=True)
    sources = [ROOT/'tests/dsp_runner.c',ROOT/'main/ncm_dsp.c']
    if os.environ.get('ZIG'):
        library=BUILD/('dsp_test.dll' if os.name=='nt' else 'dsp_test.so')
        subprocess.run([os.environ['ZIG'],'cc','-O2','-shared',f'-I{ROOT / "main"}',
                        *map(str,sources),'-o',str(library)],check=True)
    elif os.name=='nt':
        cmd = f'call "{VCVARS}" >nul && cl /nologo /std:c11 /O2 /LD /I"{ROOT / "main"}" '
        cmd += ' '.join(f'"{s}"' for s in sources) + ' /link /OUT:dsp_test.dll'
        subprocess.run(cmd,shell=True,cwd=BUILD,check=True)
        library=BUILD/'dsp_test.dll'
    else:
        library=BUILD/'dsp_test.so'
        subprocess.run(['cc','-std=c11','-O2','-shared','-fPIC',f'-I{ROOT / "main"}',
                        *map(str,sources),'-lm','-o',str(library)],check=True)
    dll=C.CDLL(str(library))
    array=np.ctypeslib.ndpointer(dtype=np.float32,ndim=1,flags='C_CONTIGUOUS')
    dll.process.argtypes=[array,array,C.c_int,C.c_int,C.POINTER(Effects),C.c_int,C.POINTER(C.c_uint32)]
    dll.process.restype=None
    return dll

def tone(rate,freq,amp,seconds=2):
    return (amp*np.sin(2*np.pi*freq*np.arange(int(rate*seconds))/rate)).astype(np.float32)

def amplitude(x,rate,freq):
    # Last whole second, after filter/mix/limiter settling.
    x=x[-rate:].astype(np.float64)
    return 2*abs(np.sum(x*np.exp(-2j*np.pi*freq*np.arange(len(x))/rate)))/len(x)

class DSPTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):cls.dll=compile_native()

    def run_dsp(self,x,s,rate=44100,volume=25):
        x=np.ascontiguousarray(x,dtype=np.float32)
        out=np.zeros_like(x)
        stats=(C.c_uint32*11)()
        self.dll.process(x,out,len(x),rate,C.byref(s),volume,stats)
        self.assertTrue(np.isfinite(out).all())
        self.assertEqual(stats[0],0,'hard-clip guard must not be needed')
        self.assertLessEqual(float(np.max(np.abs(out))),.995001)
        self.stats=stats
        return out,stats[1]+stats[2]

    def test_preset(self):
        from lupa import LuaRuntime
        package=ROOT.parent/'package'
        doc=LuaRuntime().execute((package/'settings.lua').read_text(encoding='utf8'))
        self.assertEqual([doc['eq_db'][i] for i in range(1,10)],[10.5,10,1.5,-2,-5.4,-4.8,-2.4,-3.6,-3.9])
        for key,value in dict(hpf_hz=180,vbass=True,vbass_mix=.24,vbass_drive=3.7,
                              vbass_low_hpf=80,vbass_low_lpf=200,
                              vbass_out_hpf=180,vbass_out_lpf=620).items():
            self.assertEqual(doc[key],value)
        self.assertIn('{{105,100,15,-20,-54,-48,-24,-36,-39},180,1,240,3700,80,200,180,620}',
                      (ROOT/'main/ncm_music.c').read_text(encoding='utf8'))
        self.assertIn('vbass_out_hpf:180,vbass_out_lpf:620',
                      (package/'control.html').read_text(encoding='utf8'))

    def test_virtual_bass_output_highpass(self):
        # Only the virtual bass path supplies the second harmonic in this test.
        for rate in (32000,44100,48000):
            x=tone(rate,90,.25)
            fx=settings()
            on,_=self.run_dsp(x,fx,rate)
            fx.out_low_hz=120
            old,_=self.run_dsp(x,fx,rate)
            off,_=self.run_dsp(x,settings(False),rate)
            self.assertLess(amplitude(off,rate,180),1e-5)
            self.assertGreater(amplitude(on,rate,180),.005)
            delta=20*math.log10(amplitude(on,rate,180)/amplitude(old,rate,180))
            self.assertAlmostEqual(delta,-2.23,delta=.04)

    def test_limiter_stress_and_volume(self):
        rng=np.random.default_rng(429)
        for rate in (8000,16000,22050,32000,44100,48000):
            x=rng.uniform(-1,1,rate+731).astype(np.float32)
            for volume in (0,25,60,61,80,81,100):
                out,_=self.run_dsp(x,settings(),rate,volume)
                if volume==0:self.assertFalse(np.any(out))
            _,limited=self.run_dsp(tone(rate,370,1),settings(),rate,100)
            self.assertGreater(limited,0)

    def test_nine_band_response_and_tiers(self):
        rate=44100
        def level(freq,volume,fx):
            out,_=self.run_dsp(tone(rate,freq,.02),fx,rate,volume)
            return 20*math.log10(amplitude(out,rate,freq)/effective(volume))
        fx=settings(False)
        for freq in (240,420):
            levels=[level(freq,v,fx) for v in (60,61,80,81,100)]
            self.assertAlmostEqual(levels[0],levels[1],delta=.02)
            self.assertAlmostEqual(levels[1],levels[2],delta=.02)
            self.assertLess(abs(levels[2]-levels[3]),.15)
            self.assertAlmostEqual(levels[2]-levels[4],2.50 if freq==240 else .74,delta=.12)
        neutral=settings(False)
        for i in range(2,8):neutral.gain10[i]=0
        for freq in (740,1000,1250,2800):
            self.assertLess(level(freq,50,fx),level(freq,50,neutral)-.8)
        flat_body=settings(False)
        flat_body.gain10[2]=0
        self.assertAlmostEqual(level(630,50,fx)-level(630,50,flat_body),1.5,delta=.1)

    def test_virtual_bass_rejects_vocal_leakage(self):
        for rate in (32000,44100,48000):
            x=tone(rate,125,.2)+tone(rate,440,.1)
            out,_=self.run_dsp(x,settings(),rate,70)
            harmonic=amplitude(out,rate,250)
            self.assertGreater(harmonic,.005)
            for freq in (315,565):
                self.assertLess(amplitude(out,rate,freq),.1*harmonic)

    def test_split_bass_intermodulation(self):
        # Separate the two tones before rectification. Neither tone on its
        # own has a 270 Hz harmonic. Keep the wanted second harmonics.
        for rate in (32000,44100,48000):
            x=tone(rate,105,.24)+tone(rate,165,.24)
            y,_=self.run_dsp(x,settings(),rate,100)
            self.assertGreater(amplitude(y,rate,210),.06)
            self.assertGreater(amplitude(y,rate,330),.07)
            self.assertLess(amplitude(y,rate,270),.55*amplitude(y,rate,330))

    def test_low_onset_and_release(self):
        fx=settings(False)
        fx.gain10=(C.c_int*9)();fx.hpf_hz=0
        for rate in (32000,44100,48000):
            x=tone(rate,240,.1,1)
            x[:rate//5]=0
            y,_=self.run_dsp(x,fx,rate,80)
            self.assertEqual(self.stats[10],1,'held note must not repeatedly trigger')
            def gain_db(a,b):
                span=slice(round(rate*(.2+a)),round(rate*(.2+b)))
                return 10*math.log10(np.mean(y[span]**2)/np.mean(x[span]**2)/(6.5*.86)**2)
            self.assertGreater(gain_db(.005,.015),1.2)
            self.assertLess(gain_db(.040,.060),-1.2)
            self.assertAlmostEqual(gain_db(.15,.17),0,delta=.01)
            voice=tone(rate,1250,.1,1);voice[:rate//5]=0
            y,_=self.run_dsp(voice,fx,rate,80)
            self.assertEqual(self.stats[10],0)
            np.testing.assert_allclose(y,voice*(6.5*.86),atol=1.1/32767)

    def test_full_volume_ceiling_and_device_tuning(self):
        fx=Effects((C.c_int*9)(120,100,15,-20,-45,-36,-21,-28,-36),180,1,250,4000,80,200,180,620)
        flat=settings(False)
        flat.gain10=(C.c_int*9)();flat.hpf_hz=0
        for rate in (32000,44100,48000):
            for volume in (80,100):
                # The device EQ attenuates 3.6 kHz. Drive the mid limiter
                # with flat EQ and the bass limiter with the device EQ.
                for freq,profile in ((240,fx),(3600,flat)):
                    y,_=self.run_dsp(tone(rate,freq,.97,1),profile,rate,volume)
                    self.assertEqual(self.stats[9],995)
                    self.assertAlmostEqual(float(np.max(abs(y))),.995,delta=1.1/32767)

    def test_bass_extension(self):
        fx=Effects((C.c_int*9)(120,100,0,0,-37,-38,-25,0,-8),160,1,250,4000,45,180,180,550)
        for rate in (32000,44100,48000):
            x=tone(rate,260,.75)+tone(rate,76,.25)
            out,limited=self.run_dsp(x,fx,rate,100)
            self.assertGreater(limited,0)
            self.assertGreater(amplitude(out,rate,260),.5)
        x=tone(44100,90,.25)
        def harmonic(v):
            out,_=self.run_dsp(x,fx,44100,v)
            return amplitude(out,44100,180)/effective(v)
        for v,ratio in ((61,1),(80,1),(81,.9925),(90,.925),(100,.85)):
            self.assertAlmostEqual(harmonic(v)/harmonic(60),ratio,delta=.005)

    def test_beat_under_voice(self):
        for rate in (32000,44100,48000):
            voice=tone(rate,1250,.22)
            kick=tone(rate,220,.76)
            kick[:rate//2]=0
            kick[rate:]=0
            for bass in (False,True):
                ref,_=self.run_dsp(voice,settings(bass),rate,100)
                out,_=self.run_dsp(voice+kick,settings(bass),rate,100)
                self.assertEqual(self.stats[1],0)
                self.assertGreater(self.stats[2],0)
                for start in (.6,.8,1.0):
                    window=slice(round(start*rate),round((start+.1)*rate))
                    delta=20*math.log10(amplitude(out[window],rate,1250)/amplitude(ref[window],rate,1250))
                    self.assertLess(abs(delta),.3)

    def test_ht517_power(self):
        for rate in (8000,44100,48000):
            fx=settings(False)
            fx.gain10=(C.c_int*9)();fx.hpf_hz=0
            x=tone(rate,1000,.1,1)
            out,_=self.run_dsp(x,fx,rate,100)
            self.assertEqual(self.stats[5],1)
            full_tone_mw=.65**2*10**.83*1000/4
            self.assertAlmostEqual(self.stats[3],full_tone_mw,delta=1)
            x[:rate*9//10]=0
            out,_=self.run_dsp(x,fx,rate,100)
            self.assertAlmostEqual(self.stats[3],full_tone_mw/10,delta=1)
            self.assertAlmostEqual(self.stats[4],full_tone_mw,delta=1)
            out,_=self.run_dsp(x,fx,rate,0)
            self.assertEqual(tuple(self.stats[3:5]),(0,0))

    def test_power_percentiles_and_peaks(self):
        fx=settings(False)
        fx.gain10=(C.c_int*9)();fx.hpf_hz=0
        for rate in (11025,22050,32000,44100,48000):
            x=tone(rate,1000,.04,2)
            x[:rate]=0
            x[-(rate//20):]*=3  # Five louder windows must not set P95.
            out,_=self.run_dsp(x,fx,rate,100)
            self.assertEqual(self.stats[5],2)
            pcm=out[-rate:].astype(np.float64)*32767/32768
            cuts=(np.arange(1,100)*rate+99)//100
            mw=sorted(3380.415*np.mean(t*t) for t in np.split(pcm,cuts))
            self.assertAlmostEqual(self.stats[6],mw[94],delta=1)
            self.assertAlmostEqual(self.stats[7],mw[99],delta=1)
            self.assertGreater(self.stats[7],8*self.stats[6])
            self.assertAlmostEqual(self.stats[8],78,delta=1)
            self.assertAlmostEqual(self.stats[9],780,delta=3)
        self.run_dsp(tone(rate,220,.7),settings(),rate,100)
        self.assertGreater(self.stats[8],100)
        self.assertLessEqual(self.stats[9],995)

    def test_volume_curve_and_bass_recovery(self):
        fx=settings(False)
        fx.gain10=(C.c_int*9)();fx.hpf_hz=0
        for volume,level in ((40,40),(60,66),(70,76),(80,86),(100,100)):
            x=tone(32000,1000,.08,.1)
            out,_=self.run_dsp(x,fx,32000,volume)
            np.testing.assert_allclose(out,x*6.5*level/100,atol=1.1/32767)
        x=tone(32000,180,.42,1)+tone(32000,1250,.22,1)
        # The previous 5.5x output level should remain below the ceiling.
        _,limited=self.run_dsp(x*(5.5/6.5),settings(),32000,100)
        self.assertEqual(limited,0)
        # At 6.5x this combination overloads the low band only.
        self.run_dsp(x,settings(),32000,100)
        self.assertGreater(self.stats[8],100)
        self.assertGreater(self.stats[2],0)
        self.assertEqual(self.stats[1],0)
        self.assertLessEqual(self.stats[9],995)

    def test_gain_silence_and_endpoints(self):
        fx=settings(False)
        fx.gain10=(C.c_int*9)();fx.hpf_hz=0
        for n in (1,127,128,129,255,256,257,383,384,385,731):
            x=np.zeros(n,dtype=np.float32);x[0]=.1;x[-1]=-.1
            out,_=self.run_dsp(x,fx,volume=100)
            np.testing.assert_allclose(out,x*6.5,atol=1/32767)
        out,_=self.run_dsp(np.zeros(44100),settings(),volume=100)
        self.assertFalse(np.any(out))

if __name__=='__main__':unittest.main(verbosity=2)
