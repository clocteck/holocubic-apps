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
    _fields_ = [('gain10', C.c_int*7)] + [(n,C.c_int) for n in
        ('hpf_hz','bass','mix1000','drive1000','low_hz','high_hz','out_low_hz','out_high_hz')]

def settings(bass=True):
    return Effects((C.c_int*7)(70,80,-20,-37,-30,-13,2),180,int(bass),
                   250,3500,50,180,180,600)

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
        stats=(C.c_uint32*2)()
        self.dll.process(x,out,len(x),rate,C.byref(s),volume,stats)
        self.assertTrue(np.isfinite(out).all())
        self.assertEqual(stats[0],0,'hard-clip guard must not be needed')
        self.assertLessEqual(float(np.max(np.abs(out))),.98)
        return out,stats[1]

    def test_preset(self):
        from lupa import LuaRuntime
        package=ROOT.parent/'package'
        doc=LuaRuntime().execute((package/'settings.lua').read_text(encoding='utf8'))
        self.assertEqual([doc['eq_db'][i] for i in range(1,8)],[7,8,-2,-3.7,-3,-1.3,.2])
        for key,value in dict(hpf_hz=180,vbass=True,vbass_mix=.25,vbass_drive=3.5,
                              vbass_low_hpf=50,vbass_low_lpf=180,
                              vbass_out_hpf=180,vbass_out_lpf=600).items():
            self.assertEqual(doc[key],value)
        self.assertIn('{{70,80,-20,-37,-30,-13,2},180,1,250,3500,50,180,180,600}',
                      (ROOT/'main/ncm_music.c').read_text(encoding='utf8'))
        self.assertIn('vbass_out_hpf:180,vbass_out_lpf:600',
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

    def test_seven_band_response_and_tiers(self):
        rate=44100
        def level(freq,volume,fx):
            out,_=self.run_dsp(tone(rate,freq,.02),fx,rate,volume)
            return 20*math.log10(amplitude(out,rate,freq)/volume)
        fx=settings(False)
        for freq in (220,420):
            levels=[level(freq,v,fx) for v in (60,61,80,81,100)]
            self.assertGreater(levels[0],levels[1]+2)
            self.assertAlmostEqual(levels[1],levels[2],delta=.02)
            self.assertGreater(levels[2],levels[3]+2)
            self.assertAlmostEqual(levels[3],levels[4],delta=.02)
        neutral=settings(False)
        neutral.gain10[2]=neutral.gain10[4]=0
        for freq in (630,1000,1250):
            self.assertLess(level(freq,50,fx),level(freq,50,neutral)-.8)

    def test_gain_silence_and_endpoints(self):
        fx=settings(False)
        fx.gain10=(C.c_int*7)();fx.hpf_hz=0
        for n in (1,127,128,129,255,256,257,731):
            x=np.zeros(n,dtype=np.float32);x[0]=.1;x[-1]=-.1
            out,_=self.run_dsp(x,fx,volume=100)
            np.testing.assert_allclose(out,x*5.5,atol=1/32767)
        out,_=self.run_dsp(np.zeros(44100),settings(),volume=100)
        self.assertFalse(np.any(out))

if __name__=='__main__':unittest.main(verbosity=2)
