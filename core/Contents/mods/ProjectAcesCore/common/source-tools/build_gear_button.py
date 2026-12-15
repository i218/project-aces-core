"""Rasterize the approved A-style gear pictogram with circular action arrows.
Code-native UI artwork: flat white paths, genuine alpha, no font glyphs.
"""
from pathlib import Path
import math
from PIL import Image,ImageDraw
BASE=Path(__file__).resolve().parents[2]
def draw(size):
 scale=4;im=Image.new('RGBA',(256*scale,256*scale));d=ImageDraw.Draw(im);white=(255,255,255,255);clear=(0,0,0,0)
 gear=True
 def point(x,y):return ((128+(x-148)*.70)*scale,(128+(y-134)*.70)*scale)if gear else (x*scale,y*scale)
 def poly(points):d.polygon([point(x,y)for x,y in points],fill=white)
 def rect(box):d.rectangle((*point(box[0],box[1]),*point(box[2],box[3])),fill=white)
 def circle(x,y,r,fill=white):d.ellipse((*point(x-r,y-r),*point(x+r,y+r)),fill=fill)
 # Clean upper mount, hydraulic actuator, diagonal brace and telescopic leg (variant A).
 poly([(75,32),(100,32),(100,57),(88,69),(75,62)]);circle(86,47,7,clear)
 rect((104,39,113,51));rect((117,37,160,53));rect((164,40,171,51))
 poly([(174,34),(190,32),(194,52),(177,55)])
 poly([(178,63),(197,59),(213,146),(194,150)])
 poly([(177,56),(198,52),(201,62),(179,67)])
 poly([(193,146),(216,142),(218,153),(196,158)])
 poly([(197,162),(213,158),(221,183),(200,191)])
 poly([(91,71),(102,61),(183,140),(171,151)]);circle(180,144,12);circle(180,144,5,clear)
 poly([(174,156),(190,150),(202,183),(189,190)])
 circle(186,205,31);circle(186,205,21,clear);circle(186,205,12);circle(186,205,4,clear)
 # Both arcs share the exact centre and radius. Heads are tangent to their
 # own arc endpoints, rather than independently placed triangles.
 gear=False;radius=108
 for start,end in [(100,205),(280,25)]:
  d.arc(((128-radius)*scale,(128-radius)*scale,(128+radius)*scale,(128+radius)*scale),start=start,end=end,fill=white,width=9*scale)
  a=math.radians(end);tip=(128+radius*math.cos(a),128+radius*math.sin(a));tx,ty=-math.sin(a),math.cos(a)
  bx,by=tip[0]-tx*22,tip[1]-ty*22
  poly([tip,(bx-ty*12,by+tx*12),(bx+ty*12,by-tx*12)])
 return im.resize((size,size),Image.Resampling.LANCZOS)
if __name__=='__main__':
 out=BASE/'42/media/ui/VSC';out.mkdir(parents=True,exist_ok=True);draw(128).save(out/'Gear.png')
