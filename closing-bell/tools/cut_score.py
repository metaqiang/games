"""Cut and resequence Finbone's own library and this table's surface sounds.
Usage: python3 closing-bell/tools/cut_score.py DIR_WITH_FOLEY_WAVS
Outputs two phase-aligned 32-bar stems. Nothing here runs on a player's PC.
"""
from pathlib import Path
import sys, subprocess
import numpy as np

HERE = Path(__file__).resolve().parents[1]
SOURCE = HERE.parent / "borrowed-moonlight/game/assets/audio/bgm"
OUT = HERE / 'game/audio'
SR = 32000
BEAT = 60/96
N = int(32 * 4 * BEAT * SR)
rng = np.random.default_rng(391)
def read(path):
    return np.frombuffer(subprocess.check_output(['ffmpeg','-loglevel','error','-i',str(path),
        '-ar',str(SR),'-ac','1','-f','f32le','-']), np.float32)
def cut(a,start=0,length=.85,low=30,hi=9500):
    x=a[round(start*SR):round((start+length)*SR)]
    f=np.fft.rfftfreq(len(x),1/SR)
    eq=1/(1+(low/(f+1))**10)/(1+(f/hi)**12)
    x=np.fft.irfft(np.fft.rfft(x)*eq,n=len(x))
    return x/np.max(abs(x))
felt,keys,glass=[read(SOURCE/('isle_%d.mp3'%i)) for i in [8,4,6]]
bank={
    'root':cut(felt,1.58,.58,49,155),
    'felt':cut(felt,.037,.565,159,3200),
    'key':cut(keys,.735,.54,110,2800),
    'minor':cut(keys,4.936,.64,110,3000),
    'glass':cut(glass,2.286,.61,954,1380),
    'pluck':cut(felt,1.81,.48,132,1080)
}
for id in ['stamp','paper','ticker','loss','hover','undo','wing']:
    bank[id]=cut(read(Path(sys.argv[1])/(id+'.wav')),0,.8,34,10000)
mix=[np.zeros((N,2),np.float32) for _ in range(2)]

def put(bus,id,when,shift,vol,span,pan=0,attack=.002,release=.055):
    source=bank[id]
    rate=2**(shift/12)
    n=min(round(span*SR),int((len(source)-1)/rate))
    x=np.arange(n)/SR
    dry=np.interp(x*(SR*rate),np.arange(len(source)),source)
    env=np.minimum(np.minimum(1,x/attack),np.minimum(1,(n/SR-x)/release))
    s=dry*vol*env
    p=round(when*BEAT*SR)
    at=(np.arange(n)+p)%N
    mix[bus][at,:] += s[:,None]*np.sqrt([[1-pan,1+pan]])

# Reuse the short chord stabs, with gaps for the actual bell and ticker.
seq=[(0,0),(-2,1),(-5,0),(-2,1),(0,0),(5,0),(2,1),(-2,1),
     (0,0),(-2,1),(-5,0),(0,1),(5,0),(3,0),(2,1),(-2,1)]
for j in range(32):
    b=4*j
    trans,m=seq[(j+8*(j//16))%16]
    root=trans-m
    chord='minor' if m else 'key'
    pickup=seq[(j+1+8*((j+1)//16))%16]
    nxt=pickup[0]-pickup[1]
    # The two shutter clicks leave a swung gap before the next quarter.
    for k in range(4):
        if j%8==7 and k==3: continue
        if j in (16,17,24,25) and k==1: continue
        t=b+k
        if k in [0,2]:
            put(0,'loss',t,-6,.30 if k==0 else .21,.18,0,.002,.06)
            put(0,'stamp',t,-6,.068,.072,-.06)
        else:
            put(0,'stamp',t+.012,2,.081,.10,.11)
            put(0,'paper',t+.025,3,.085,.107,.18,.009,.07)
        put(1,'undo',t+.584,10+rng.uniform(-1.5,1.5),.14,.056,-.23)
        put(1,'wing',t+.558,13,.089 if k%2 else .044,.11,.23)
        if (j+k)%3:
            put(1,'ticker',t+.008,5,.047,.066,.31)
    for k,pitch,duration,level in [(0,root,.354,.28),(1.57,root+7,.183,.167),
        (2.07,root,.248,.209),(3.54,nxt+(1 if j%2 else -1),.204,.145)]:
        put(0,'root',b+k,pitch,level,duration,0,.009,.055)
    phrases = [[(.007,.182,.47),(1.585,.113,.187),(2.56,.125,.30)],
               [(.01,.158,.39),(1.012,.121,.23),(2.582,.139,.39)],
               [(.006,.196,.43),(2.035,.125,.27),(3.08,.084,.165)],
               [(.011,.15,.36),(1.57,.113,.21),(2.54,.16,.41)]]
    for k,v,sp in phrases[(j+j//8)%4]:
        if j%4==3 and k>2:continue
        put(0,chord,b+k,trans,v,sp,-.165,.005,.085)
    if j%4==3:
        for r in [0,.29,.64]:
            put(1,'stamp',b+3+r,2+r*7,.104,.069,.23)
    pattern=[[(.58,0), (1,4), (2.57,9)],[(.05,7),(1.58,3),(3,0)],
             [(.56,4),(1.58,2),(2,0),(3.56,7)],[(1,7),(1.6,3)],
             [(.58,4),(2,2),(2.56,4)],[(0,0),(.59,4),(2.58,7)],
             [(.59,0),(1.57,3),(2,7),(3,10)],[(.58,7),(2,5),(2.58,3)]][j%8]
    for k,interval in pattern:
        if m and interval==4: interval=3
        note=root+interval
        # Isolated texture from a sustained high partial, pitched down.
        if j not in [7,15,24,25,31] or k<1.4:
            put(0,'glass',b+k,-22+note,.119,.48,.21,.008,.21)
        if j%4!=2 or k<1:
            put(1,'felt',b+k,note,.092,.254,.10,.008,.095)
        if j in [2,3,10,11,14,18,19,22,26,27,30]:
            put(1,'glass',b+k+.272,-10+note,.041,.31,-.32,.013,.14)
    if j%4 in [1,3]:
        put(0,'pluck',b+3.072,root,.121,.276,-.18,.012,.075)
for track,name in zip(mix,['ticker-room','fast-tape']):
    # Wrap tails at the sample boundary, including the stereo room returns.
    wet=track.copy()
    for i,delay in enumerate([.059,.081,.139,.206,.46875,.9375]):
        wet+=np.roll(track[:,::-1],int(SR*delay),axis=0)*[.102,.07,.061,.044,.095,.041][i]
    track[:]=np.tanh(wet*1.65)
    print(name,'length',N/SR,'max',np.max(abs(track)),'rms',np.std(track))
    subprocess.run(['ffmpeg','-loglevel','error','-y','-f','f32le','-ar',str(SR),'-ac','2','-i','-',
       '-map_metadata','-1','-c:a','vorbis','-strict','-2','-b:a','152k',str(OUT/(name+'.ogg'))],input=track.tobytes(),check=True)
