package vsc.render;
import java.lang.ref.WeakReference;
import java.lang.reflect.Method;
import java.util.*;
import org.joml.Matrix4f;
import zombie.vehicles.BaseVehicle;
/** Static aircraft leaves use last successfully rendered poses, not last captured poses. */
public final class AircraftModelMotion {
 private AircraftModelMotion() {}
 private record Draw(int index,WeakReference<Object> key,WeakReference<Object> mesh,WeakReference<BaseVehicle> owner) {}
 private record Batch(Object models,int stamp,List<Draw> draws) {}
 private record Last(Matrix4f matrix,WeakReference<Object> mesh,WeakReference<BaseVehicle> owner) {}
 private record Pending(Object scene,Map<Object,Last> poses,float sink) {}
 private record Presented(Map<Object,Last> poses,float sink) {}
 private static final Map<Object,Batch> captures=Collections.synchronizedMap(new WeakHashMap<>());
 private static final ThreadLocal<Presented> previous=new ThreadLocal<>();
 private static final ThreadLocal<Pending> pending=new ThreadLocal<>();
 private static Method sinkMethod;
 public static int start(Object frame,BaseVehicle v) {
  if(AircraftRender.profile(v)==null)return -1;
  return ((Number)AircraftRender.get(AircraftRender.get(AircraftRender.get(frame,"scene"),"models"),"count")).intValue();
 }
 public static void captured(Object frame,BaseVehicle v,int first) {
  if(first<0 || AircraftRender.profile(v)==null)return;
  Object scene=AircraftRender.get(frame,"scene"),models=AircraftRender.get(scene,"models");
  int stamp=((Number)AircraftRender.get(models,"stamp")).intValue(),count=((Number)AircraftRender.get(models,"count")).intValue();
  Batch batch=captures.get(scene);
  if(batch==null || batch.models!=models || batch.stamp!=stamp){batch=new Batch(models,stamp,new ArrayList<>());captures.put(scene,batch);}
  Object[] keys=(Object[])AircraftRender.get(models,"keys"),meshes=(Object[])AircraftRender.get(models,"meshes");int[] palettes=(int[])AircraftRender.get(models,"palette");
  for(int i=first;i<count;i++)if(keys[i]!=null && palettes[i]<0)
   batch.draws.add(new Draw(i,new WeakReference<>(keys[i]),new WeakReference<>(meshes[i]),new WeakReference<>(v)));
 }
 static float sink(Object scene)throws Exception {
  if(sinkMethod==null){sinkMethod=Class.forName("viewpoint.render.FarRelief").getDeclaredMethod("sink",scene.getClass());sinkMethod.setAccessible(true);}
  return ((Number)sinkMethod.invoke(null,scene)).floatValue();
 }
 public static void prepare(Object scene)throws Exception {
  pending.remove();
  Batch batch=captures.get(scene);Presented old=previous.get();boolean cut=(Boolean)AircraftRender.get(scene,"cameraCut");
  // While walking, Viewpoint blends the plane like any other external vehicle.
  // Its input MOTION record belongs to simulation snapshots, not rendered frames.
  boolean ownCamera=AircraftTemporal.active(scene);
  if(!ownCamera)previous.remove();
  Map<Object,Last> current=ownCamera?new WeakHashMap<>():null;
  float sink=ownCamera?sink(scene):0;
  if(batch!=null && batch.stamp==((Number)AircraftRender.get(batch.models,"stamp")).intValue()) {
   float[] values=(float[])AircraftRender.get(batch.models,"values");int[] flags=(int[])AircraftRender.get(batch.models,"flags");
   if(values.length!=flags.length*68)throw new IllegalStateException("unsupported Viewpoint model record layout");
   Object[] keys=(Object[])AircraftRender.get(batch.models,"keys"),meshes=(Object[])AircraftRender.get(batch.models,"meshes");
   int solid=batch.models.getClass().getField("SOLID").getInt(null);
   for(Draw draw:batch.draws) {
    Object key=draw.key.get();BaseVehicle owner=draw.owner.get();int i=draw.index,offset=i*68;
    if(key==null || owner==null || keys[i]!=key || meshes[i]!=draw.mesh.get())continue;
    // Registered rigid aircraft geometry must not be perforated by Viewpoint's
    // near-camera body-clearing dither. Crew retain their separate SELF policy.
    flags[i]|=solid;
    values[offset+55]=flags[i];
    if(!ownCamera)continue;
    Matrix4f now=new Matrix4f().set(values,offset);if(!now.isFinite())continue;
    Last before=old==null || cut?null:old.poses.get(key);
    if(before!=null && before.owner.get()==owner && before.mesh.get()==meshes[i]) {
     Matrix4f matrix=new Matrix4f(before.matrix);matrix.m31(matrix.m31()-(sink-old.sink));matrix.get(values,offset+36);flags[i]|=8;
    } else flags[i]&=~8; // New/replaced/cut geometry has no trustworthy object history.
    values[offset+55]=flags[i]; // ModelDraws' packed INDICES.w must match its CPU flags.
    current.put(key,new Last(now,new WeakReference<>(meshes[i]),new WeakReference<>(owner)));
   }
  }
  if(ownCamera)pending.set(new Pending(scene,current,sink));
 }
 public static void finish(Object scene) {
  Pending p=pending.get();pending.remove();
  if(p!=null && p.scene==scene)previous.set(new Presented(p.poses,p.sink));
 }
 /** Installed ModelPass disables attachment 3 before VehiclePass.gbuffer even
     though vehicle_gbuffer.frag outputs motion there. Restore its native output. */
 public static boolean vehicleVelocity(Object pass,Object context,boolean enable)throws Exception {
  Object scene=AircraftRender.get(context,"scene");Batch batch=captures.get(scene);
  if(enable){
   if(!AircraftTemporal.active(scene))return false;
   if(batch==null || batch.stamp!=((Number)AircraftRender.get(batch.models,"stamp")).intValue())return false;
   int[] materials=(int[])AircraftRender.get(batch.models,"material");boolean found=false;
   for(Draw draw:batch.draws)if(draw.owner.get()!=null && draw.index<materials.length && materials[draw.index]>=0){found=true;break;}
   if(!found)return false;
  }
  Object targets=AircraftRender.get(AircraftRender.get(pass,"models"),"targets");
  Method method=targets.getClass().getDeclaredMethod("velocity",boolean.class);method.setAccessible(true);method.invoke(targets,enable);
  return true;
 }
}
