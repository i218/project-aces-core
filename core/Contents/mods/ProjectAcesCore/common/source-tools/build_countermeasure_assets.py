"""Procedural countermeasure inventory/particle assets; no real pyrotechnic design."""
from pathlib import Path
import math,random,wave,struct
from PIL import Image,ImageDraw
from build_escape_assets import save
COMMON=Path(__file__).resolve().parents[1];MEDIA=COMMON.parent/'42/media'
def build():
    vertices=[];normals=[];uvs=[];faces=[]
    for axis in range(3):
        j=len(vertices)
        if axis==0:v=[(-.3,-.3,0),(.3,-.3,0),(.3,.3,0),(-.3,.3,0)]
        elif axis==1:v=[(0,-.3,-.3),(0,-.3,.3),(0,.3,.3),(0,.3,-.3)]
        else:v=[(-.3,0,-.3),(.3,0,-.3),(.3,0,.3),(-.3,0,.3)]
        vertices+=v;normals += [(0,1,0)]*4;uvs += [(0,1),(1,1),(1,0),(0,0)]
        faces += [(j,j+1,j+2),(j,j+2,j+3),(j+2,j+1,j),(j+3,j+2,j)]
    save('VSC_IRFlare',vertices,normals,uvs,faces)
    # Cuboid magazine with a 5 x 6 schematic face, not an engineering drawing.
    v=[(-.13,-.04,-.17),(.13,-.04,-.17),(.13,.04,-.17),(-.13,.04,-.17),(-.13,-.04,.17),(.13,-.04,.17),(.13,.04,.17),(-.13,.04,.17)]
    save('VSC_FlareCassette',v,[(0,1,0)]*8,[(0,1),(1,1),(1,0),(0,0)]*2,[(0,1,2),(0,2,3),(4,6,5),(4,7,6),(0,4,5),(0,5,1),(3,2,6),(3,6,7),(0,3,7),(0,7,4),(1,5,6),(1,6,2)])
    for frame,strength in enumerate([1,.82,.94,.28]):
        im=Image.new('RGBA',(64,64));pixels=im.load()
        for y in range(64):
            for x in range(64):
                r=math.hypot((x-31.5)/31.5,(y-31.5)/31.5)
                alpha=max(0,1-r)**2*strength
                pixels[x,y]=(255,int(145+110*max(0,1-r*2)),int(55+200*max(0,1-r*3)),round(alpha*255))
        im.save(MEDIA/f'textures/Vehicles/VSC_IRFlare{frame}.png')
    im=Image.new('RGBA',(64,64),(82,88,72,255));d=ImageDraw.Draw(im)
    for x in range(5):
        for y in range(6):d.rectangle((4+x*12,3+y*10,10+x*12,9+y*10),fill=(36,38,32),outline=(193,163,91))
    im.save(MEDIA/'textures/Vehicles/VSC_FlareCassette.png')
    icon=Image.new('RGBA',(64,64));d=ImageDraw.Draw(icon);d.polygon([(8,19),(45,9),(57,39),(18,54)],fill=(91,99,72),outline=(208,211,182))
    for x in range(5):
        for y in range(6):d.rectangle((14+x*6,20+y*4,17+x*6,22+y*4),fill=(220,187,109))
    icon.save(MEDIA/'textures/Item_VSCIRFlareCassette.png')
    rng=random.Random(115)
    with wave.open(str(MEDIA/'sound/VSC_FlareRelease.wav'),'wb') as out:
        out.setnchannels(1);out.setsampwidth(2);out.setframerate(22050)
        out.writeframes(b''.join(struct.pack('<h',int((rng.random()*2-1)*10000*math.exp(-i/400)))for i in range(3308)))
if __name__=='__main__':build()
