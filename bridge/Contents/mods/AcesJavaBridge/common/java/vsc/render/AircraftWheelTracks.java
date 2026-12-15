package vsc.render;
import java.util.*;
import org.joml.Vector3f;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.vehicles.BaseVehicle;
/** Optional True Weathers adapter: geometry only, no weather/save/network edits. */
public final class AircraftWheelTracks {
 private AircraftWheelTracks(){}
 private record State(long at,Vector3f[] points,boolean contact){}
 private static final Map<BaseVehicle,State> states=Collections.synchronizedMap(new WeakHashMap<>());
 private static final ThreadLocal<Scope> current=new ThreadLocal<>();
 public static final class Scope {
  final Scope previous;final BaseVehicle vehicle;final State state;final boolean aircraft;
  float x=Float.NaN,y=Float.NaN,angle,length;
  Scope(Scope p,BaseVehicle v,State s,boolean a){previous=p;vehicle=v;state=s;aircraft=a;}
  public boolean skip(){return aircraft && (state==null || !state.contact || System.nanoTime()-state.at>250_000_000L);}
 }
 @LuaMethod(name="VSCSetAircraftWheelTracks",global=true)
 public static void update(BaseVehicle v,String points,boolean contact){
  if(v==null || AircraftRender.profile(v)==null)return;
  if(points==null || points.length()>512){states.remove(v);return;}
  String[] rows=points.split(";",-1);if(rows.length<2 || rows.length>4){states.remove(v);return;}
  Vector3f[] local=new Vector3f[rows.length];
  try{for(int i=0;i<rows.length;i++){
   String[] p=rows[i].split(":",-1);if(p.length!=3)throw new IllegalArgumentException();
   local[i]=new Vector3f(Float.parseFloat(p[0]),Float.parseFloat(p[1]),Float.parseFloat(p[2]));
   if(!local[i].isFinite() || local[i].length()>50)throw new IllegalArgumentException();
  }}catch(RuntimeException invalid){states.remove(v);return;}
  states.put(v,new State(System.nanoTime(),local,contact));
 }
 public static Scope begin(BaseVehicle v){Scope s=new Scope(current.get(),v,states.get(v),AircraftRender.profile(v)!=null);current.set(s);return s;}
 public static void end(Object token){Scope s=(Scope)token;if(s.previous==null)current.remove();else current.set(s.previous);}
 public static float[] wheels(float[] ordinary){
  Scope s=current.get();if(s==null || !s.aircraft || s.skip())return ordinary;
  float[] result=new float[8];
  // True Weathers' four-slot format and rear-wheel relay stay intact. The
  // duplicate nose slot of tricycle gear is removed at its mark insertion.
  int[] order=s.state.points.length==3?new int[]{0,0,1,2}:s.state.points.length==2?new int[]{0,1,0,1}:new int[]{0,1,2,3};
  for(int i=0;i<4;i++){
   Vector3f p=s.vehicle.jniTransform.basis.transform(new Vector3f(s.state.points[order[i]]));
   result[i*2]=s.vehicle.getX()+p.x;result[i*2+1]=s.vehicle.getY()+p.z;
  }
  return result;
 }
 public static boolean duplicate(float x,float y,float angle,float kind,float length){
  Scope s=current.get();if(s==null || !s.aircraft || s.skip() || kind!=2)return false;
  boolean same=Math.abs(x-s.x)<.0001f && Math.abs(y-s.y)<.0001f && Math.abs(angle-s.angle)<.0001f && Math.abs(length-s.length)<.0001f;
  s.x=x;s.y=y;s.angle=angle;s.length=length;return same;
 }
}
