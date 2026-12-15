package vsc.render;
import java.util.*;
import java.lang.ref.WeakReference;
import org.joml.*;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.vehicles.BaseVehicle;
/** Immutable final-camera snapshots; no dependency on Viewpoint at class-load time. */
public final class CannonView {
 private CannonView(){}
 private record Bound(WeakReference<BaseVehicle> vehicle,double x,double y,double z){}
 public record Camera(Matrix4f matrix,double x,double y,double z,long at,Object panini,Object relief){}
 private static final Map<Object,Bound> bound=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<Object,Camera> scenes=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<Object,Double> heights=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<BaseVehicle,Camera> latest=Collections.synchronizedMap(new WeakHashMap<>());
 public static void bind(Object frame,BaseVehicle vehicle){
  try{Object scene=AircraftRender.get(frame,"scene");
  bound.put(scene,new Bound(new WeakReference<>(vehicle),AircraftRender.number(frame,"camX"),AircraftRender.number(frame,"camY"),AircraftRender.number(frame,"camZ")*AircraftRender.HEIGHT_SCALE));}catch(Exception error){AircraftRender.failure("cannon camera binding",error);}
 }
 public static void capture(Object scene,Matrix4f view) {
  try{
  Bound b=bound.get(scene);if(b==null)return;
  Matrix4f projection=new Matrix4f((Matrix4f)AircraftRender.get(scene,"projection"));
  Class<?> panini=Class.forName("viewpoint.render.Panini");
  Object warp=panini.getMethod("of",Matrix4f.class,float.class).invoke(null,projection,AircraftRender.number(scene,"panini"));
  Camera camera=new Camera(projection.mul(view),b.x,b.y,b.z,System.nanoTime(),warp,AircraftRender.get(scene,"relief"));
  scenes.put(scene,camera);BaseVehicle v=b.vehicle.get();if(v!=null)latest.put(v,camera);
  heights.put(scene,eyeHeight(b.z,view));
  }catch(Exception error){AircraftRender.failure("cannon camera projection",error);}
 }
 public static Camera scene(Object scene){return scenes.get(scene);}
 public static double eyeHeight(double origin,Matrix4f view){return origin+new Matrix4f(view).invert().m31();}
 public static double height(Object scene){return heights.getOrDefault(scene,Double.NaN);}
 public static Vector3f relative(Camera c,double x,double y,double z)throws Exception {
  float lift=c.relief==null?0:((Number)c.relief.getClass().getMethod("scene",double.class,double.class).invoke(c.relief,x,z)).floatValue();
  return airRelative(c,x,y,z).add(0,lift,0);
 }
 static Vector3f airRelative(Camera c,double x,double y,double z){
  return new Vector3f((float)-(x-c.x),(float)(y-c.z),(float)-(z-c.y));
 }
 public static float[] project(Camera c,double x,double y,double z)throws Exception {
  Vector4f clip=c.matrix.transform(new Vector4f(relative(c,x,y,z),1));
  return clip(c,clip);
 }
 private static float[] clip(Camera c,Vector4f clip)throws Exception {
  // Retain near/behind and XY clipping; no terrain/far-plane dependency.
  if(!Float.isFinite(clip.x+clip.y+clip.z+clip.w)||clip.w<=.05f||clip.z < -clip.w)return null;
  float[] out={clip.x/clip.w,clip.y/clip.w};
  if(c.panini!=null)c.panini.getClass().getMethod("toScreen",float.class,float.class,float[].class).invoke(c.panini,out[0],out[1],out);
  return java.lang.Math.abs(out[0])<=1&&java.lang.Math.abs(out[1])<=1?out:null;
 }
 /** Pure direction at infinity: camera translation, altitude and terrain relief cannot move it. */
 public static float[] direction(Camera c,double x,double y,double z)throws Exception {
  double length=java.lang.Math.sqrt(x*x+y*y+z*z);
  if(!Double.isFinite(length)||length<1e-9)return null;
  return clip(c,c.matrix.transform(new Vector4f((float)(-x/length),(float)(y/length),(float)(-z/length),0)));
 }
 @LuaMethod(name="VSCProjectAircraftDirection",global=true)
 public static String direction(BaseVehicle vehicle,double x,double y,double z){
  Camera c=latest.get(vehicle);
  if(c==null||System.nanoTime()-c.at>500_000_000L||!AircraftRender.viewpointEnabled())return "";
  try{float[] p=direction(c,x,y,z);return p==null?"":Float.toString(p[0])+"|"+Float.toString(p[1]);}
  catch(Exception e){AircraftRender.failure("aircraft direction projection",e);return "";}
 }
 @LuaMethod(name="VSCProjectCannonPoint",global=true)
 public static String project(BaseVehicle vehicle,double x,double y,double z){
  return project(vehicle,x,y,z,true);
 }
 @LuaMethod(name="VSCProjectCannonTracerPoint",global=true)
 public static String projectTracer(BaseVehicle vehicle,double x,double y,double z){
  return project(vehicle,x,y,z,false);
 }
 private static String project(BaseVehicle vehicle,double x,double y,double z,boolean terrainPoint){
  Camera c=latest.get(vehicle);
  if(c==null||System.nanoTime()-c.at>500_000_000L||!Double.isFinite(x+y+z)||!AircraftRender.viewpointEnabled())return "";
  try{float[] p=terrainPoint?project(c,x,y,z):clip(c,c.matrix.transform(new Vector4f(airRelative(c,x,y,z),1)));
   return p==null?"":Float.toString(p[0])+"|"+Float.toString(p[1]);}
  catch(Exception e){AircraftRender.failure("cannon projection",e);return "";}
 }
}
