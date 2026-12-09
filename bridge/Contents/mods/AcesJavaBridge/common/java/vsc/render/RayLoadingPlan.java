package vsc.render;
import java.util.*;
/** Bounded chunk-space cone and maneuver history; no game state or I/O. */
public final class RayLoadingPlan {
 public static final int CHUNK=8,MAX=96;
 private final LinkedHashSet<Long> retained=new LinkedHashSet<>();
 private double dx=0,dy=1,lowSpeed=Double.NaN,lastX=Double.NaN,lastY;
 public double length,width;public boolean reset;
 public static long key(int x,int y){return ((long)x<<32)|(y&0xffffffffL);}
 public static int x(long key){return (int)(key>>32);}public static int y(long key){return (int)key;}
 public Set<Long> keys(){return Collections.unmodifiableSet(retained);}
 public Set<Long> update(double x,double y,double vx,double vy,int cap){
  return update(x,y,vx,vy,cap,Math.min(MAX,cap));
 }
 Set<Long> update(double x,double y,double vx,double vy,int coneCap,int historyCap){
  return update(x,y,vx,vy,coneCap,historyCap,0);
 }
 Set<Long> update(double x,double y,double vx,double vy,int coneCap,int historyCap,double leadTiles){
  if(!Double.isFinite(x+y+vx+vy)||Math.abs(x)>260000||Math.abs(y)>260000||Math.hypot(vx,vy)>2000){retained.clear();reset=true;return keys();}
  double speed=Math.hypot(vx,vy),cx=x/CHUNK,cy=y/CHUNK;
  reset=Double.isFinite(lastX)&&Math.hypot(x-lastX,y-lastY)>Math.max(96,speed*.5+32);
  if(reset){retained.clear();lowSpeed=Double.NaN;}
  lastX=x;lastY=y;
  boolean accelerating=Double.isFinite(lowSpeed)&&speed>lowSpeed+Math.max(3,lowSpeed*.08);
  lowSpeed=!Double.isFinite(lowSpeed)||accelerating?speed:Math.min(lowSpeed,speed);
  if(speed>1){dx=vx/speed;dy=vy/speed;}
  length=4+Math.min(150,speed)*.16+leadTiles/CHUNK;width=1+4/(1+speed/25);
  var cone=new ArrayList<Long>();int reach=(int)Math.ceil(length+width+2);
  for(int xx=(int)Math.floor(cx)-reach;xx<=(int)Math.floor(cx)+reach;xx++)for(int yy=(int)Math.floor(cy)-reach;yy<=(int)Math.floor(cy)+reach;yy++){
   double ox=xx+.5-cx,oy=yy+.5-cy,along=ox*dx+oy*dy,side=Math.abs(ox*dy-oy*dx);
   if(ox*ox+oy*oy<=4 || along>=0&&along<=length&&side<=1.3+(width-1.3)*along/length)cone.add(key(xx,yy));
  }
  cone.sort(Comparator.comparingDouble(k->Math.hypot(x(k)+.5-cx,y(k)+.5-cy)));
  int limit=Math.max(1,Math.min(MAX,coneCap));if(cone.size()>limit)cone.subList(limit,cone.size()).clear();
  var active=new LinkedHashSet<>(cone);
  retained.removeIf(k->accelerating&&!active.contains(k)||Math.hypot(x(k)+.5-cx,y(k)+.5-cy)>length+12);
  var result=new LinkedHashSet<>(active);
  int capacity=Math.max(limit,historyCap);
  for(long k:retained)if(result.size()<capacity)result.add(k);
  retained.clear();retained.addAll(result);return keys();
 }
}
