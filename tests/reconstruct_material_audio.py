"""Diagnostic 8s mix from actual Godot player leases, NOT a recorded device."""
import json,wave
from pathlib import Path
import numpy as np
p=Path(__file__).resolve().parents[1]
a=p/'artifacts'
data=json.loads((a/'material-audio-events-0.4.2.json').read_text())
rate=44100;dur=data['seconds'];events=data['events'];x=np.zeros(rate*dur,dtype=np.float64)
for slot in range(4):
    seq=[e for e in events if e['slot']==slot]
    for i,e in enumerate(seq):
        with wave.open(str(p/'assets/sfx'/e['file']),'rb') as w:
            assert (w.getframerate(),w.getnchannels(),w.getsampwidth(),w.getcomptype())==(rate,1,2,'NONE')
            y=np.frombuffer(w.readframes(w.getnframes()),dtype='<i2').astype(np.float64)/32768.
        start=max(0,round(e['start']*rate));end=min(len(x),start+len(y))
        if i+1<len(seq):end=min(end,round(seq[i+1]['start']*rate))
        if end>start:x[start:end]+=y[:end-start]*10**(e['gain_db']/20)
assert np.max(np.abs(x))<1
out=a/'Material-gameplay-audio-0.4.2-reconstruction.wav'
with wave.open(str(out),'wb') as w:
    w.setnchannels(1);w.setsampwidth(2);w.setframerate(rate)
    w.writeframes(np.rint(x*32767).astype('<i2').tobytes())
print('Audio reconstruction only; captured real event files',sorted({e['file'] for e in events}),'count',len(events),'peak',float(np.max(np.abs(x))))
