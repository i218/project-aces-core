package vsc.render;
import java.util.*;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import zombie.vehicles.BaseVehicle;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import se.krka.kahlua.integration.annotations.LuaMethod;
/** Immutable model-frame positions, using Viewpoint's bounded native point lights. */
public final class AircraftExhaustLight {
 private AircraftExhaustLight(){}
 private record Spec(Vector3f point,float heat,float radius){}
 private record Light(Vector3f point,float red,float green,float blue,float radius,int vehicleId){}
 private record Point(Vector3f point,float red,float green,float blue,float radius){}
 private static final Map<BaseVehicle,Map<Integer,Point>> points=Collections.synchronizedMap(new WeakHashMap<>());
 @LuaMethod(name="VSCSetAircraftPointLight",global=true)
 public static synchronized void point(BaseVehicle v,int id,double x,double y,double z,double red,double green,double blue,double radius){
  if(v==null||id<0||id>15)return;
  if(radius<=0){var entries=points.get(v);if(entries!=null){entries.remove(id);if(entries.isEmpty())points.remove(v);}return;}
  if(!AircraftSpeed.registered(v)||!Double.isFinite(x+y+z+red+green+blue+radius)||Math.abs(x)+Math.abs(y)+Math.abs(z)>100||Math.min(red,Math.min(green,blue))<0||Math.max(red,Math.max(green,blue))>2||radius>8)return;
  points.computeIfAbsent(v,k->new HashMap<>()).put(id,new Point(new Vector3f((float)x,(float)y,(float)z),(float)red,(float)green,(float)blue,(float)radius));
 }
 private static final Map<BaseVehicle,Spec> sources=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<Object,Snapshot> scenes=new WeakHashMap<>();
 private record TorchApi(java.lang.reflect.Method round,boolean vehicleId){}
 private static TorchApi torchApi;
 private static boolean torchApiChecked;
 private static final class Snapshot {long frame;boolean applied;Map<Integer,Light> lights=new LinkedHashMap<>();Snapshot(long n){frame=n;}}
 public static synchronized void begin(Object frame){
  try {
   Object scene=AircraftRender.get(frame,"scene");long number=((Number)AircraftRender.get(frame,"number")).longValue();
   if(sources.isEmpty()&&points.isEmpty()){scenes.remove(scene);return;}
   Snapshot old=scenes.get(scene);if(old==null || old.frame!=number)scenes.put(scene,new Snapshot(number));
  }catch(Throwable t){AircraftRender.failure("exhaust light frame",t);}
 }
 @LuaMethod(name="VSCSetAircraftExhaustLight",global=true)
 public static void update(BaseVehicle v,double x,double y,double z,double heat,double radius){
  if(v==null)return;if(heat<=0){sources.remove(v);return;}
  if(!AircraftSpeed.registered(v) || !Double.isFinite(x+y+z+heat+radius) || Math.abs(x)+Math.abs(y)+Math.abs(z)>100 || heat>2 || radius<1 || radius>8)return;
  sources.put(v,new Spec(new Vector3f((float)x,(float)y,(float)z),(float)heat,(float)radius));
 }
 private static synchronized void stage(Object scene,long frame,int vehicleId,Vector3f point,float heat,float radius){
  Snapshot snapshot=scenes.get(scene);if(snapshot==null || snapshot.frame!=frame){snapshot=new Snapshot(frame);scenes.put(scene,snapshot);}
  int id=vehicleId*17;
  if(snapshot.lights.size()<32 || snapshot.lights.containsKey(id))snapshot.lights.put(id,new Light(new Vector3f(point),heat,heat*.42f,heat*.12f,radius,vehicleId));
 }
 public static void capture(Object frame,ModelSlotRenderData slot,BaseVehicle v){
  try {
   Spec spec=sources.get(v);var extras=points.get(v);if(spec==null&&extras==null || slot==null || slot.modelData.isEmpty())return;
   var root=slot.modelData.get(0);if(root.xfrm==null)return;
   Class<?> capture=Class.forName("viewpoint.models.VehicleCapture");
   Matrix4f place=new Matrix4f((Matrix4f)AircraftRender.field(capture,"place").get(null)).mul(root.xfrm);
   Object scene=AircraftRender.get(frame,"scene");long number=((Number)AircraftRender.get(frame,"number")).longValue();
   if(spec!=null){Vector3f point=place.transformPosition(new Vector3f(spec.point));if(point.isFinite())stage(scene,number,v.getId(),point,spec.heat,spec.radius);}
   if(extras!=null)synchronized(AircraftExhaustLight.class){
    Snapshot snapshot=scenes.get(scene);if(snapshot!=null)for(var e:extras.entrySet()){
     var light=e.getValue();Vector3f point=place.transformPosition(new Vector3f(light.point));
     if(point.isFinite()&&snapshot.lights.size()<32)snapshot.lights.put(v.getId()*17+e.getKey()+1,new Light(point,light.red,light.green,light.blue,light.radius,v.getId()));
    }
   }
  }catch(Throwable t){AircraftRender.failure("exhaust light snapshot",t);}
 }
 private static TorchApi resolveTorchApi(Object scene){
  if(!torchApiChecked){
   torchApiChecked=true;
   try {
    Class<?> torches=Class.forName("viewpoint.light.Torches");
    Class<?>[] args={scene.getClass(),float.class,float.class,float.class,float.class,float.class,float.class,float.class};
    java.lang.reflect.Method method;
    boolean wantsVehicleId;
    try {
     var withVehicle=Arrays.copyOf(args,args.length+1);withVehicle[args.length]=int.class;
     method=torches.getDeclaredMethod("round",withVehicle);wantsVehicleId=true;
    }catch(NoSuchMethodException oldVersion){
     method=torches.getDeclaredMethod("round",args);wantsVehicleId=false;
    }
    method.setAccessible(true);
    torchApi=new TorchApi(method,wantsVehicleId);
   }catch(ReflectiveOperationException | RuntimeException t){AircraftRender.failure("exhaust point light",t);}
  }
  return torchApi;
 }
 public static synchronized void render(Object scene){
  Snapshot snapshot=scenes.get(scene);if(snapshot==null || snapshot.applied)return;snapshot.applied=true;
  var api=resolveTorchApi(scene);if(api==null)return;
  try {
   for(Light light:snapshot.lights.values()) {
    Vector3f p=light.point;
    var added=(Boolean)(api.vehicleId
      ? api.round.invoke(null,scene,p.x,p.y,p.z,light.radius,light.red,light.green,light.blue,light.vehicleId)
      : api.round.invoke(null,scene,p.x,p.y,p.z,light.radius,light.red,light.green,light.blue));
    if(!added)break;
   }
  }catch(ReflectiveOperationException | RuntimeException t){torchApi=null;AircraftRender.failure("exhaust point light",t);}
 }
}
