package vsc.render;
import java.util.*;
import java.lang.ref.WeakReference;
import org.joml.Matrix4f;
import org.joml.Quaternionf;
import org.joml.Vector3f;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import zombie.core.skinnedmodel.model.VehicleModelInstance;
import zombie.vehicles.BaseVehicle;
/** Bind the owned camera to the same immutable model snapshot the frame draws. */
public final class AircraftCameraFrame {
 private AircraftCameraFrame() {}
 private static final Map<BaseVehicle,Float> cockpitYaw=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<Object,Quaternionf> cockpit=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<Object,WeakReference<BaseVehicle>> owned=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<Object,Long> alignedChase=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<Object,Vector3f> eyes=Collections.synchronizedMap(new WeakHashMap<>());
 public static void localEye(Object frame,Vector3f eye){eyes.put(frame,new Vector3f(eye));}
 public static void begin(Object frame,BaseVehicle vehicle){
  CannonView.bind(frame,vehicle);
  AircraftExhaustLight.begin(frame);
  AircraftTemporal.capture(frame,vehicle);
  BaseVehicle previous=owner(frame);
  AircraftTelemetry.begin(frame,vehicle==null || AircraftRender.freeCamera(frame)?null:vehicle);
  if(AircraftRender.profile(vehicle)==null || AircraftRender.freeCamera(frame)) {
   alignedChase.remove(frame);
   owned.remove(frame);cockpit.remove(frame);eyes.remove(frame);AircraftCockpit.forget(frame,previous);
   AircraftChase.forget(frame,previous);
   if(previous!=null)cockpitYaw.remove(previous);
  } else {
   if(previous!=vehicle){alignedChase.remove(frame);cockpit.remove(frame);eyes.remove(frame);if(previous!=null)cockpitYaw.remove(previous);}
   owned.put(frame,new WeakReference<>(vehicle));
   rotation(frame,vehicle.jniTransform.getRotation(new Quaternionf()));
  }
 }
 private static BaseVehicle owner(Object frame){var ref=owned.get(frame);return ref==null?null:ref.get();}
 public static boolean active(Object frame){return AircraftRender.javaPresentation() && owner(frame)!=null && !AircraftRender.freeCamera(frame);}
 static long frameNumber(Object frame){return ((Number)AircraftRender.get(frame,"number")).longValue();}
 static boolean chaseAligned(Object frame){Long at=alignedChase.get(frame);return at!=null && at==frameNumber(frame);}
 private static void rotation(Object frame,Quaternionf q) {
  BaseVehicle vehicle=owner(frame);if(vehicle==null || !Float.isFinite(q.x) || !Float.isFinite(q.y) || !Float.isFinite(q.z) || !Float.isFinite(q.w) || q.lengthSquared()<1e-8f)return;
  float yaw=cockpitYaw.computeIfAbsent(vehicle,v->AircraftRender.number(frame,"viewYaw"));
  Quaternionf local=new Quaternionf(q).rotateY(yaw-(float)Math.PI/2).normalize();
  cockpit.put(frame,new Quaternionf(-local.x,local.y,-local.z,local.w));
 }
 public static boolean turn(Object frame,float[] vector) {
  if(!active(frame) || (Boolean)AircraftRender.get(AircraftRender.get(frame,"cameraShot"),"on"))return false;
  Quaternionf q=cockpit.get(frame);if(q==null)return false;
  Vector3f result=q.transform(new Vector3f(vector[0],vector[1],vector[2]));
  vector[0]=result.x;vector[1]=result.y;vector[2]=result.z;return true;
 }
 public static void eye(Object frame,float[] out){
  if(!active(frame))return;
  out[0]=AircraftRender.number(frame,"eyeX");out[1]=AircraftRender.number(frame,"eyeY");out[2]=AircraftRender.number(frame,"eyeZ");
  AircraftTelemetry.placed(frame,out);
 }
 public static void align(Object frame,ModelSlotRenderData slot,BaseVehicle vehicle)throws Exception {
  var p=AircraftRender.profile(vehicle);
  if(owner(frame)!=vehicle || p==null || AircraftRender.freeCamera(frame) || slot.modelData.isEmpty())return;
  var root=slot.modelData.get(0);
  if(!(root.modelInstance instanceof VehicleModelInstance) || root.xfrm==null)return;
  // VehicleCapture has just calculated its native placement matrix. Its slot may
  // predate the live JNI pose; never read live body coordinates on the render thread.
  Class<?> capture=Class.forName("viewpoint.models.VehicleCapture");
  Matrix4f matrix=new Matrix4f((Matrix4f)AircraftRender.field(capture,"place").get(null)).mul(root.xfrm);
  if(!matrix.isFinite())return;
  Vector3f centre=matrix.transformPosition(new Vector3f());
  Vector3f localEye=eyes.get(frame);
  Vector3f eye=matrix.transformPosition(localEye==null?new Vector3f(p.x(),p.y(),p.z()):new Vector3f(localEye));
  AircraftRender.put(frame,"eyeX",eye.x);AircraftRender.put(frame,"eyeY",eye.y);AircraftRender.put(frame,"eyeZ",eye.z);AircraftRender.put(frame,"eyeLean",0f);
  Object shot=AircraftRender.get(frame,"cameraShot");
  float previousY=AircraftRender.number(shot,"pivotY");
  AircraftRender.put(shot,"pivotX",centre.x);AircraftRender.put(shot,"pivotY",centre.y);AircraftRender.put(shot,"pivotZ",centre.z);
  Quaternionf rotation=null;
  float determinant=matrix.determinant3x3();
  if(Math.abs(determinant)>1e-8f){
   // Viewpoint camera axes are (-east,up,-south). Undo only that proper rotation.
   Matrix4f basis=new Matrix4f().scaling(-1,1,-1).mul(matrix);
   // A mirrored vehicle mesh still has a usable up and forward axis.
   if(determinant<0)basis.scale(-1,1,1);
   rotation=basis.getUnnormalizedRotation(new Quaternionf()).normalize();
   if(determinant>0){
    AircraftRender.tilt(frame,rotation);
    rotation(frame,rotation);
    AircraftCockpit.rotation(frame,rotation);
   }
  }
  AircraftChase.anchor(shot,centre.y-previousY,rotation);
  alignedChase.put(frame,frameNumber(frame));
  AircraftLandingLight.align(frame,vehicle,centre,determinant>0?rotation:null);
  AircraftTelemetry.align(frame,vehicle,centre);
  AircraftTemporal.aligned(frame);
 }
}
