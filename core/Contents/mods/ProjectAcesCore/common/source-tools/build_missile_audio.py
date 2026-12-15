"""Small original procedural game cues; no recorded or third-party audio."""
from pathlib import Path
import wave,math,random,struct
ROOT=Path(__file__).resolve().parents[2]/'42/media'
def build():
 out=ROOT/'sound';out.mkdir(exist_ok=True);rate=22050;specs=[('VSCIRSearch',.10,700),('VSCIRLock',.20,1100),('VSCMissileLaunch',.45,0),('VSCMissileImpact',.55,0)]
 lines=['module Base {']
 for name,seconds,hz in specs:
  rng=random.Random(147);data=[]
  for i in range(int(seconds*rate)):
   t=i/rate;envelope=min(1,t/.008)*min(1,(seconds-t)/.02)
   value=math.sin(t*math.tau*hz)*.3 if hz else rng.uniform(-1,1)*math.exp(-t*7)*.55
   data.append(struct.pack('<h',int(value*envelope*24000)))
  with wave.open(str(out/(name+'.wav')),'wb')as f:f.setnchannels(1);f.setsampwidth(2);f.setframerate(rate);f.writeframes(b''.join(data))
  lines.append('sound '+name+' { category = Vehicle, clip { file = media/sound/'+name+'.wav, volume = 0.35, distanceMin = 2, distanceMax = '+('10'if hz else '100')+', } }')
 (ROOT/'scripts/VSC_MissileSounds.txt').write_bytes(('\n'.join(lines)+'\n}\n').encode())
if __name__=='__main__':build()
