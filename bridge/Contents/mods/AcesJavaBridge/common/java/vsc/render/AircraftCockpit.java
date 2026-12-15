package vsc.render;
import java.lang.ref.WeakReference;
import java.util.*;
import org.joml.Matrix4f;
import org.joml.Quaternionf;
import org.joml.Vector3f;
import zombie.vehicles.BaseVehicle;
/** Aircraft-relative head look and the same captured model basis as the cockpit eye. */
public final class AircraftCockpit {
 private AircraftCockpit() {}
 private static final Map<BaseVehicle,Look> looks=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<Object,Pose> poses=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<Object,WeakReference<Object>> scenes=Collections.synchronizedMap(new WeakHashMap<>());
 private static final class Look {float yaw,pitch,inputYaw,inputPitch;long stamp;boolean pending;}
 private record Pose(WeakReference<BaseVehicle> vehicle,Quaternionf rotation,float yaw,float pitch,float inputYaw,float inputPitch,long stamp) {}
 public static void forget(Object frame,BaseVehicle vehicle){poses.remove(frame);if(vehicle!=null)looks.remove(vehicle);}
 public static void capture(Object frame,BaseVehicle vehicle,long now,long moved) {
  if(vehicle==null || AircraftRender.profile(vehicle)==null || AircraftRender.freeCamera(frame)){forget(frame,vehicle);return;}
  float inputYaw=AircraftRender.number(frame,"viewYaw"),inputPitch=AircraftRender.number(frame,"viewPitch");
  Look look=looks.get(vehicle);
  if(look==null){look=new Look();look.inputYaw=inputYaw;look.inputPitch=inputPitch;look.stamp=moved;looks.put(vehicle,look);}
  else {
   if(moved>look.stamp)look.pending=true;
   if(look.pending && now>=moved && now-moved<=250_000_000L) {
    float dy=wrap(inputYaw-look.inputYaw),dp=inputPitch-look.inputPitch;
    if(Math.abs(dy)+Math.abs(dp)>1e-6f){look.yaw=wrap(look.yaw+dy);look.pitch=clamp(look.pitch+dp);look.pending=false;}
   } else look.pending=false;
   look.inputYaw=inputYaw;look.inputPitch=inputPitch;look.stamp=moved;
  }
  poses.put(frame,new Pose(new WeakReference<>(vehicle),vehicle.jniTransform.getRotation(new Quaternionf()),look.yaw,look.pitch,inputYaw,inputPitch,moved));
  scenes.put(AircraftRender.get(frame,"scene"),new WeakReference<>(frame));
 }
 public static void rotation(Object frame,Quaternionf rotation) {
  Pose p=poses.get(frame);if(p==null)return;
  poses.put(frame,new Pose(p.vehicle,new Quaternionf(rotation),p.yaw,p.pitch,p.inputYaw,p.inputPitch,p.stamp));
 }
 public static boolean finalView(Object scene,Matrix4f view,float[] eye)throws Exception {
  var reference=scenes.get(scene);Object frame=reference==null?null:reference.get();Pose pose=frame==null?null:poses.get(frame);
  if(pose==null || pose.vehicle.get()==null || !AircraftCameraFrame.active(frame) || AircraftRender.freeCamera(frame)
   || (Boolean)AircraftRender.get(AircraftRender.get(frame,"cameraShot"),"on"))return false;
  // Use the live first-person lens, not a chase/cinematic or previously
  // captured projection. Retain this frame's viewport aspect ratio.
  Matrix4f projection=(Matrix4f)AircraftRender.get(scene,"projection");
  float aspect=projection.m11()/projection.m00();
  if(Float.isFinite(aspect) && aspect>0) {
   Class<?> settings=Class.forName("viewpoint.core.View");
   float fov=((Number)settings.getMethod("fovY",boolean.class).invoke(null,false)).floatValue();
   projection.setPerspective(fov,aspect,.05f,400f);
   settings.getField("frameFovY").setFloat(null,fov);
  }
  float yaw=pose.yaw,pitch=pose.pitch;
  // Preserve mouse input read after frame capture. Automatic world-yaw follow
  // has no input timestamp and must never cancel the aircraft's own rotation.
  Class<?> look=Class.forName("viewpoint.input.Look");
  long moved=((Number)look.getMethod("movedNanos").invoke(null)).longValue();
  if(moved>pose.stamp){yaw=wrap(yaw+wrap(look.getField("yaw").getFloat(null)-pose.inputYaw));pitch=clamp(pitch+look.getField("pitch").getFloat(null)-pose.inputPitch);}
  Quaternionf q=new Quaternionf(-pose.rotation.x,pose.rotation.y,-pose.rotation.z,pose.rotation.w).normalize();
  Vector3f direction=q.transform(new Vector3f((float)Math.sin(yaw)*(float)Math.cos(pitch),(float)Math.sin(pitch),-(float)Math.cos(yaw)*(float)Math.cos(pitch)));
  Vector3f up=q.transform(new Vector3f(0,1,0));
  Vector3f position=new Vector3f(AircraftRender.number(frame,"eyeX"),AircraftRender.number(frame,"eyeY"),AircraftRender.number(frame,"eyeZ"));
  view.setLookAt(position,new Vector3f(position).add(direction),up);
  Class<?> renderer=Class.forName("viewpoint.render.WorldRenderer");
  ((Matrix4f)AircraftRender.field(renderer,"cullView").get(null)).set(view);
  ((Matrix4f)AircraftRender.field(renderer,"handView").get(null)).set(view);
  eye[0]=position.x;eye[1]=position.y;eye[2]=position.z;
  return true;
 }
 private static float wrap(float value){return (float)Math.atan2(Math.sin(value),Math.cos(value));}
 private static float clamp(float value){return Math.max(-1.48f,Math.min(1.48f,value));}
}
