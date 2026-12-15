"""Rebuild only Project Aces procedural common escape geometry; no aircraft assets."""
from pathlib import Path
import math,wave
from PIL import Image,ImageDraw
COMMON=Path(__file__).resolve().parents[1];MEDIA=COMMON.parent/'42/media'
def model(*args):pass

def save(name,v,n,u,f):
 lines=['# Project Zomboid Mesh','# Procedural Project Aces geometry; no aircraft source','1.00000000',name,'3','32','0','VertexArray','12','NormalArray','24','TextureCoordArray',str(len(v))]
 for a,b,c in zip(v,n,u):lines.extend(', '.join(f'{x:.8f}'for x in row)for row in (a,b,c))
 lines+=['# Number of Faces:',str(len(f))]+[', '.join(map(str,t))for t in f]
 path=MEDIA/f'models/{name}.txt';path.parent.mkdir(parents=True,exist_ok=True);path.write_text('\n'.join(lines)+'\n',encoding='utf-8',newline='\n')
 def rows(values):return ',\n'.join(';'.join(str(x)for x in row)+';'for row in values)+';\n'
 faces=rows([(3,*face)for face in f]);text='xof 0303txt 0032\nMesh '+name+' {\n'+str(len(v))+';\n'+rows(v)+str(len(f))+';\n'+faces
 text+='MeshNormals {\n'+str(len(n))+';\n'+rows(n)+str(len(f))+';\n'+faces+'}\n'
 text+='MeshTextureCoords {\n'+str(len(u))+';\n'+rows(u)+'}\n}\n'
 path=MEDIA/f'models_X/{name}.x';path.parent.mkdir(parents=True,exist_ok=True);path.write_text(text,encoding='ascii',newline='\n')
def build():
 path=MEDIA/'sound/VSC_Silence.wav';path.parent.mkdir(parents=True,exist_ok=True)
 with wave.open(str(path),'wb')as out:out.setnchannels(1);out.setsampwidth(2);out.setframerate(8000);out.writeframes(bytes(1600))
 (MEDIA/'textures/Vehicles').mkdir(parents=True,exist_ok=True)
 # New procedural dome and thin suspension ribbons, explicitly not original F-16 art.
 vv=[];nn=[];uu=[];ff=[]
 for ring in range(9):
  a=(ring/8)*math.pi/2
  for sector in range(33):
   b=sector/32*2*math.pi;vv.append((3*math.sin(a)*math.cos(b),6+1.2*math.cos(a),3*math.sin(a)*math.sin(b)))
   nn.append((math.sin(a)*math.cos(b),math.cos(a),math.sin(a)*math.sin(b)));uu.append((sector/32,ring/8))
 for r in range(8):
  for s in range(32):
   a=r*33+s;b=a+33;ff.extend([(a,b,a+1),(a+1,b,b+1),(a+1,b,a),(b+1,b,a+1)])
 for i in range(16):
  a=i/16*math.pi*2;x,z=3*math.cos(a),3*math.sin(a);j=len(vv)
  vv.extend([(x-.008,6,z),(x+.008,6,z),(-.008,.8,0),(.008,.8,0)]);nn.extend([(0,0,1)]*4);uu.extend([(0,0),(1,0),(0,1),(1,1)])
  ff.extend([(j,j+1,j+2),(j+1,j+3,j+2),(j+2,j+1,j),(j+2,j+3,j+1)])
 save('VSC_Parachute',vv,nn,uu,ff);model('VSC_Parachute','VSC_ParachuteCloth')
 Image.new('RGBA',(4,4),(198,204,171,255)).save(MEDIA/'textures/Vehicles/VSC_ParachuteCloth.png')
 Image.new('RGBA',(4,4),(0,0,0,0)).save(MEDIA/'textures/Vehicles/VSC_DetachedInvisible.png')
 shadow=Image.new('RGBA',(128,128));ImageDraw.Draw(shadow).ellipse((8,36,120,92),fill=(0,0,0,115));shadow.save(MEDIA/'textures/Vehicles/VSC_DetachedShadow.png')
 root='VSC_DetachedRoot';vv=[(-3,-1,-3),(3,-1,-3),(3,8,-3),(-3,8,-3),(-3,-1,3),(3,-1,3),(3,8,3),(-3,8,3)];ff=[(0,1,2),(0,2,3),(4,6,5),(4,7,6)]
 save(root,vv,[(0,0,1)]*8,[(0,0)]*8,ff);model(root,'VSC_DetachedInvisible','vsc_detached')

if __name__=='__main__':build()
