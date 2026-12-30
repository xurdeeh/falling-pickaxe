"""Approved D normal / E hard. 10 short Foley audio-only effects.
Run with Python 3, NumPy and FFmpeg. All source recordings and stem recipes
are contained in the local archive. No music, synthesis or electronic effects.
"""
from pathlib import Path
import subprocess, zipfile, json, hashlib, wave, io
import numpy as np
ROOT=Path(__file__).resolve().parents[3]
ORIGIN=Path(__file__).resolve().parent
OUT=ROOT/'assets'/'sfx'
DIST_LIC=ROOT/'assets'/'licenses'/'Foley-audio.txt'
ARCHIVE=ORIGIN/'Falling-Pickaxe-Foley-Options-A-E.zip'
WOOD=ORIGIN/'default_tool_breaks.2.ogg'
SR=44100
CC_BY='https://creativecommons.org/licenses/by/3.0/'
CC_SA='https://creativecommons.org/licenses/by-sa/3.0/'
CC0='https://creativecommons.org/publicdomain/zero/1.0/'

def sha(b):return hashlib.sha256(b).hexdigest()

with zipfile.ZipFile(ARCHIVE) as z:
    M=json.loads(z.read('FOLEY-MANIFEST.json'))
    rendered={}
    for v in ['D','E']:
        for rec in M['variants'][v]['stems']:
            b=z.read(rec['path'])
            assert sha(b)==rec['sha256']
            rendered[(v,Path(rec['path']).name)]=(b,rec)
    for n,rec in M['sources'].items():
        assert sha(z.read('source/'+n))==rec['sha256']
assert sha(ARCHIVE.read_bytes())=='3018228fe9b1fb458dd273d03d458f6154018a3c03c7adf0a8acc803ba539a90'
sources=dict(M['sources'])
sources['default_tool_breaks.2.ogg']={
    'author':'HerbertBoland',
    'title':'CrackingDryWood.wav',
    'origin':'https://freesound.org/people/HerbertBoland/sounds/33206/',
    'repo':'https://github.com/minetest-game/default/blob/master/sounds/default_tool_breaks.2.ogg',
    'credits':'https://github.com/minetest-game/default#sounds',
    'license':CC_BY,
    'license_note':'Repository derivative credited as CC BY 3.0; the original Freesound page currently displays CC BY 4.0.',
    'sha256':sha(WOOD.read_bytes())
}

def load_wav(b):
    with wave.open(io.BytesIO(b),'rb') as w:
        assert (w.getframerate(),w.getnchannels(),w.getsampwidth(),w.getcomptype())==(SR,1,2,'NONE')
        return np.frombuffer(w.readframes(w.getnframes()),dtype='<i2').astype(np.float64)/32767.
def fade(x,start=.0015,end=.020):
    y=x.copy();a=min(len(y)//3,round(SR*start));b=min(len(y)//3,round(SR*end))
    y[:a]*=np.sin(np.linspace(0,np.pi/2,a))**2
    y[-b:]*=np.cos(np.linspace(0,np.pi/2,b))**2
    y[0]=y[-1]=0
    return y
def eq(x,low=55,high=7200):
    f=np.fft.rfftfreq(len(x),1/SR);return np.fft.irfft(np.fft.rfft(x)*(f*f/(f*f+low*low))/(1+(f/high)**4),n=len(x))
def normal(x,db):
    # Maintain a short fade, remove any negligible DC in derivative only.
    y=x.copy()
    with np.errstate(divide='ignore',invalid='ignore'):
        y*=10**(db/20)/max(1e-8,np.max(np.abs(y)))
    y[0]=y[-1]=0
    return y
def layer(items):
    n=max(round(delay*SR)+len(x) for x,delay,db in items)
    y=np.zeros(n)
    for x,delay,db in items:
        i=round(delay*SR);y[i:i+len(x)]+=x*10**(db/20)
    return y
def wav(x):
    y=np.rint(x*32767).astype('<i2')
    buf=io.BytesIO()
    with wave.open(buf,'wb') as w:
        w.setnchannels(1);w.setsampwidth(2);w.setframerate(SR);w.writeframes(y.tobytes())
    return buf.getvalue()
def record(dest,b,inputs,license,ops,from_stems=None):
    assert dest.endswith('.wav')
    p=OUT/dest;p.write_bytes(b);x=load_wav(b)
    peak=20*np.log10(max(abs(x)));rms=20*np.log10(np.sqrt(np.mean(x*x)))
    assert np.isfinite(x).all() and -30 < peak <= -6 and .03<len(x)/SR<.6 and x[0]==x[-1]==0
    assert abs(np.mean(x))<.003 and np.max(np.abs(np.diff(x)))<.9
    return {'path':'assets/sfx/'+dest,'sha256':sha(b),'bytes':len(b),'duration_sec':len(x)/SR,'peak_dbfs':round(float(peak),2),'rms_dbfs':round(float(rms),2),'dc_mean':round(float(np.mean(x)),8),'sources':list(dict.fromkeys(inputs)),'license':license,'operations':ops,'approved_stem_references':from_stems or []}

OUT.mkdir(parents=True,exist_ok=True)
records=[]
def exact(v,n,dest=None):
    b,rec=rendered[(v,n)]
    r=record(dest or n,b,rec['inputs'],rec['license'],{'type':'bit-exact approved stem copied; no resampling, gain or processing','original_operations':rec['operations']},[rec['path']]);assert r['sha256']==rec['sha256']
    records.append(r);return r
for n in ['stone_1.wav','stone_2.wav','stone_3.wav','dirt_1.wav','dirt_2.wav']: exact('D',n)
exact('E','hard.wav')
# Ore is a natural, light D hit including a very short real stone/metal contact
# with grit. It is the exact D hard stem rather than inventing a metallic ping.
exact('D','hard.wav','ore.wav')

def stem(v,n):
    b,rec=rendered[(v,n)];return load_wav(b),rec
# Subtle release: use the quiet tail of D dirt/stone movement, without any
# oscillator, pitch or swoosh. This is a soft dry shift rather than percussion.
g,gd=stem('D','dirt_2.wav')
d=normal(fade(eq(g[:round(SR*.115)],low=150,high=2300),start=.012,end=.031),-18)
records.append(record('drop.wav',wav(d),gd['inputs'],gd['license'],{'type':'truncate to 115ms, band-limit, 12ms fade-in and 31ms fade-out, peak -18dBFS','approved_stem_operations':[gd['operations']]},[gd['path']]))
# TNT in this fantasy game is a compact dense rubble impact (not a realistic
# weapon/explosive recording), combining approved E solid Foley and gravel.
h,hd=stem('E','stone_2.wav')
q,qd=stem('E','gravel.wav')
t=normal(fade(layer([(h,0,-1.0),(q,.027,-2.5),(q[:round(SR*.095)],.125,-11.5)]),.002,.036),-10.5)
records.append(record('tnt.wav',wav(t),hd['inputs']+qd['inputs'],CC0 if hd['license']==CC0 and qd['license']==CC0 else (CC_SA if CC_SA in [hd['license'],qd['license']] else CC_BY),{'type':'compact rubble mix, E dense stone at 0ms -1dB; E gravel at 27ms -2.5dB; brief gravel tail 125ms -11.5dB; fade 2/36ms, peak -10.5dBFS','approved_stem_operations':[hd['operations'],qd['operations']]},[hd['path'],qd['path']]))
# Real dry-wood snap from the licensed Minetest Foley adaptation of
# HerbertBoland's field recording, followed by very short natural tool grit.
raw=subprocess.check_output(['ffmpeg','-v','error','-i',str(WOOD),'-ac','1','-ar',str(SR),'-f','f32le','-'])
x=np.frombuffer(raw,dtype='<f4').astype(np.float64)
idx=np.flatnonzero(abs(x)>max(1e-5,max(abs(x))*.012));assert len(idx)>0
a=max(0,int(idx[0])-round(.006*SR));b=min(len(x),int(idx[-1])+round(.03*SR),a+round(.31*SR))
wood=normal(fade(eq(x[a:b],low=100,high=6500),.0014,.020),-9)
tool,td=stem('D','hard.wav')
snap=normal(fade(layer([(wood,0,0),(tool,.048,-10)]),.002,.027),-8.5)
records.append(record('break.wav',wav(snap),['default_tool_breaks.2.ogg']+td['inputs'],CC_BY if td['license']!=CC_SA else CC_SA,{'type':'actual dry wood crack + quiet D tool/stone grit','wood_trim_seconds':[a/SR,b/SR],'wood_highpass_hz':100,'wood_lowpass_hz':6500,'layer_delay_seconds':.048,'layer_gain_db':-10,'peak_dbfs':-8.5,'approved_stem_operations':[td['operations']]},[td['path']]))

by_name={Path(r['path']).name:r for r in records}
order=['drop.wav','stone_1.wav','stone_2.wav','stone_3.wav','dirt_1.wav','dirt_2.wav','ore.wav','hard.wav','tnt.wav','break.wav']
assert set(by_name)==set(order) and len({r['sha256'] for r in records})==10
assert sum(r['bytes'] for r in records)<1_000_000
# With 4 voices and existing gain -5 dB (release -4), even simultaneous
# maximum peaks cannot hit full-scale before other OS/device processing.
gain_bound=4*max(10**((r['peak_dbfs']+(-4 if Path(r['path']).name=='drop.wav' else -5))/20) for r in records)
assert gain_bound<1
manifest={'format':'44,100 Hz mono signed PCM16 WAV','sources':sources,'archive_sha256':sha(ARCHIVE.read_bytes()),'effects':[by_name[n] for n in order],'sum_bytes':sum(r['bytes'] for r in records),'worst_case_4_voice_linear_peak_bound':gain_bound,'preview':{'duration_sec':7.0,'cues':[{'at':round(.15+i*.66,3),'event':n} for i,n in enumerate(order)]}}
(ORIGIN/'production-manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')

# Document exact source links and per-file licenses in shipped license file.
notes=[
'Глубже / Falling Pickaxe — approved D normal / E hard Foley audio',
'All effects are edits of licensed non-musical Foley/short game sounds. No music, external unlicensed recordings, synthetic pitches or electronic effects.',
'',
'Exact copied stems: D stone_1/2/3, dirt_1/2, D hard->ore, E hard->hard.',
'Derived: drop quiet dry movement, TNT compact stone rubble, break real dry wood snap and quiet grit.',
'Source attribution and license per distributed WAV follow. CC BY-SA applies to derivative audio only, not game code.',
'',
]
for r in manifest['effects']:
    notes += [r['path'], 'Derivative audio license: '+r['license'], 'Modification: '+r['operations']['type']]
    for name in r['sources']:
        a=sources[name]
        notes += ['Source: '+name+' — '+a['author'], 'Source URL: '+a['origin'], 'Source license: '+a['license']]
        if 'repo' in a: notes+=['Source repository: '+a['repo'],'Source credits: '+a['credits']]
        if 'license_note' in a: notes += [a['license_note']]
        if 'preview' in a: notes += ['Public preview used: '+a['preview']]
    notes+=['']
notes += ['CC0: '+CC0,'CC BY 3.0: '+CC_BY,'CC BY-SA 3.0: '+CC_SA,'Full SHA256 provenance, source recordings and editing recipes are also included in the separate source archive.']
DIST_LIC.parent.mkdir(parents=True,exist_ok=True);DIST_LIC.write_text('\n'.join(notes)+'\n')
# Separate dry audition sequence, exactly the shipped audio at its original
# asset levels. No bed, no crossfade, no speech.
preview=np.zeros(round(7.0*SR))
for i,n in enumerate(order):
    y=load_wav((OUT/n).read_bytes());t=round((.15+i*.66)*SR)
    preview[t:t+len(y)]=y
(ROOT/'D-E-Approved-Foley-preview.wav').write_bytes(wav(preview))
print('All 10 effects validated, sum bytes',manifest['sum_bytes'],'4-voice peak bound',round(gain_bound,4))
for n in order:
    r=by_name[n]
    print(n,round(r['duration_sec'],3),r['peak_dbfs'],r['sha256'],'exact' if r['operations']['type'].startswith('bit-exact') else 'derived')
