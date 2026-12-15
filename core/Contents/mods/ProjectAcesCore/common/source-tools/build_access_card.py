"""Build inventory sizes and original procedural smart-keycard ground geometry."""
from pathlib import Path
import math
from PIL import Image, ImageDraw
from build_escape_assets import save

COMMON=Path(__file__).resolve().parents[1]
MEDIA=COMMON.parent/'42/media'

def build():
    source=Image.open(COMMON/'artwork/access-card-source.png').convert('RGBA')
    # Technical icon normalization only; retain the generated artwork and alpha.
    bounds=source.getchannel('A').point(lambda a:255 if a>96 else 0).getbbox()
    artwork=source.crop(bounds)
    artwork.thumbnail((60,60),Image.Resampling.LANCZOS)
    icon=Image.new('RGBA',(64,64));icon.alpha_composite(artwork,((64-artwork.width)//2,(64-artwork.height)//2))
    target=MEDIA/'textures/Item_VSCAircraftAccessCard.png';target.parent.mkdir(parents=True,exist_ok=True);icon.save(target)
    preview=source.crop(bounds);preview.thumbnail((384,384),Image.Resampling.LANCZOS)
    preview.save(COMMON/'artwork/access-card-preview.png')
    colors=[(44,46,49,255),(160,166,171,255),(20,22,24,255),(60,165,229,255),(215,220,225,255)]
    texture=Image.new('RGBA',(64,64),colors[0]);draw=ImageDraw.Draw(texture)
    for i,color in enumerate(colors):draw.rectangle((i*12,0,i*12+11,63),fill=color)
    texture.save(MEDIA/'textures/VSC_AccessCard.png')
    vertices=[];normals=[];uvs=[];faces=[]
    def tri(a,b,c,color):
        u=[b[i]-a[i] for i in range(3)];v=[c[i]-a[i] for i in range(3)]
        n=(u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]);length=math.sqrt(sum(x*x for x in n));n=tuple(x/length for x in n)
        first=len(vertices);vertices.extend((a,b,c));normals.extend([n]*3)
        uvs.extend([((color*12+3)/64,.25),((color*12+9)/64,.25),((color*12+6)/64,.75)]);faces.append((first,first+1,first+2))
    def rounded(cx,cz,w,l,r):
        result=[]
        for x,z,start in [(cx+w/2-r,cz+l/2-r,0),(cx-w/2+r,cz+l/2-r,90),(cx-w/2+r,cz-l/2+r,180),(cx+w/2-r,cz-l/2+r,270)]:
            for j in range(5):
                angle=math.radians(start+j*22.5);result.append((x+r*math.cos(angle),z+r*math.sin(angle)))
        return result
    def prism(poly,bottom,top,color):
        for i in range(1,len(poly)-1):
            a,b,c=poly[0],poly[i],poly[i+1]
            tri((a[0],top,a[1]),(c[0],top,c[1]),(b[0],top,b[1]),color)
            tri((a[0],bottom,a[1]),(b[0],bottom,b[1]),(c[0],bottom,c[1]),color)
        for i,a in enumerate(poly):
            b=poly[(i+1)%len(poly)]
            tri((a[0],bottom,a[1]),(b[0],top,b[1]),(a[0],top,a[1]),color)
            tri((a[0],bottom,a[1]),(b[0],bottom,b[1]),(b[0],top,b[1]),color)
    prism(rounded(0,0,.055,.085,.006),0,.004,0)
    prism(rounded(0,.032,.053,.018,.004),.0002,.0042,1)
    for z in [-.024,-.007,.010]:prism(rounded(-.014,z,.014,.013,.003),.004,.005,2)
    # Raised lock/unlock marks and a simple light pictogram, matching the icon.
    for z in [-.024,-.007]:
        prism(rounded(-.014,z+.001,.005,.004,.0005),.005,.0052,4)
        for x in [-.016,-.012]:prism(rounded(x,z-.002,.0008,.003,.0003),.005,.0052,4)
        prism(rounded(-.014,z-.0035,.004,.0008,.0003),.005,.0052,4)
    prism(rounded(-.014,.010,.004,.004,.0018),.005,.0052,4)
    prism(rounded(-.017,-.035,.005,.0018,.0008),.004,.0042,3)
    save('VSC_AccessCard',vertices,normals,uvs,faces)
    print('Built smart keycard: 64px RGBA icon and',len(faces),'procedural ground triangles')

if __name__=='__main__':build()
