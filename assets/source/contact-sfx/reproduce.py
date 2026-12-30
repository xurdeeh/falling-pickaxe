"""Reproduce approved E contact-only derivatives from existing licensed SFX.
Requires Python, NumPy and SciPy (review used SciPy 1.17.0); no external files.
Original approved clips remain byte-for-byte unchanged. --verify only compares.
"""
import argparse, hashlib, io, json, pathlib, wave
import numpy as np
from scipy.signal import butter,sosfilt
ROOT=pathlib.Path(__file__).resolve().parents[3]
SR=44100; N=round(.038*SR); REF_N=round(.045*SR); COMMON_GAIN=1.7; DB=-11
sha=lambda b:hashlib.sha256(b).hexdigest()
def read(path):
    with wave.open(str(path),'rb') as w:
        assert (w.getframerate(),w.getnchannels(),w.getsampwidth())==(SR,1,2)
        return np.frombuffer(w.readframes(w.getnframes()),dtype='<i2').astype(np.float64)/32767

def reproduce(group):
    path=ROOT/'assets/sfx'/f'{group}_break.wav'; ref_path=ROOT/'assets/sfx'/f'{group}_hit_1.wav'
    # Match the precise E review: same causal two-pole-per-edge Butterworth
    # 180–2100 Hz, first 38 ms, 14 ms raised-cosine end, .5 ms attack ramp.
    raw=read(path); ref=read(ref_path)[:REF_N]*10**(DB/20)*COMMON_GAIN
    ref[-round(.011*SR):]*=np.linspace(1,0,round(.011*SR))
    target_rms=np.sqrt(np.mean(ref*ref)); peak_limit=min(.17,np.max(np.abs(ref))*1.05)
    x=sosfilt(butter(2,[180,2100],btype='bandpass',fs=SR,output='sos'),raw)[:N]
    m=min(len(x),round(.014*SR));x[-m:]*=(np.cos(np.linspace(0,np.pi,m))+1)*.5
    m=min(len(x),round(.0005*SR));x[:m]*=np.linspace(0,1,m)
    x*=min(.67*target_rms/np.sqrt(np.mean(x*x)),peak_limit/max(1e-9,abs(x).max()))
    # Remove presentation-only common gain and runtime -11dB: the actual
    # device's SoundDirector adds -11dB; relative primary loudness is E exact.
    x/=COMMON_GAIN*10**(DB/20)
    b=io.BytesIO()
    with wave.open(b,'wb') as w:
        w.setnchannels(1);w.setsampwidth(2);w.setframerate(SR);w.writeframes(np.rint(x*32767).astype('<i2').tobytes())
    return b.getvalue(), {'source':str(path.relative_to(ROOT)),'source_sha256':sha(path.read_bytes()),'reference':str(ref_path.relative_to(ROOT)),'reference_sha256':sha(ref_path.read_bytes()),'samples':N,'rate':SR,'duration_ms':1000*N/SR,'gain_db':DB,'license':'CC BY-SA 3.0' if group=='hard' else 'CC BY 3.0','pcm_peak':float(abs(x).max())}

def main():
    arg=argparse.ArgumentParser();arg.add_argument('--verify',action='store_true');opt=arg.parse_args();rows={}
    for group in ('stone','hard'):
        b,row=reproduce(group);dest=ROOT/'assets/contact_sfx'/f'{group}.wav';row['sha256']=sha(b);rows[str(dest.relative_to(ROOT))]=row
        if opt.verify:assert dest.read_bytes()==b
        else:dest.write_bytes(b)
    manifest={'review':'E — stone chip; accepted actual trace 965b6d7316db29ac49380fe91269a8a1bf9dcebe1c0ca3d722a48ce812aaa824','files':rows,'transform':'PCM16 mono44.1k, first 38ms of exact licensed material break; causal Butterworth order2 bandpass180–2100Hz, .5ms attack and 14ms cosine tail, target 67% reference hit energy/limited peak; runtime -11dB, no added audio material. The reference hit contributes only level calibration.'}
    dest=ROOT/'assets/source/contact-sfx/manifest.json';b=(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n').encode()
    if opt.verify:assert dest.read_bytes()==b
    else:dest.write_bytes(b)
    print('E contact PCM verified',rows)
if __name__=='__main__':main()
