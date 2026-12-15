package vsc.render;
import java.lang.ref.WeakReference;
import java.util.*;
import zombie.vehicles.BaseVehicle;
/** One camera-cut per captured discontinuity. No GL, renderer settings or live render-thread physics reads. */
public final class AircraftTemporal {
 private AircraftTemporal() {}
 private record Capture(WeakReference<Object> frame,WeakReference<BaseVehicle> owner,long revision) {}
 private record Presented(WeakReference<BaseVehicle> owner,long revision,boolean third,boolean model) {}
 private static final Map<Object,Capture> captures=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Set<Object> aligned=Collections.newSetFromMap(new WeakHashMap<>());
 private static final ThreadLocal<Presented> previous=new ThreadLocal<>();
 public static void capture(Object frame,BaseVehicle vehicle) {
  Object scene=AircraftRender.get(frame,"scene");synchronized(aligned){aligned.remove(scene);}
  if(AircraftRender.profile(vehicle)==null || AircraftRender.freeCamera(frame)){captures.remove(scene);return;}
  try{captures.put(scene,new Capture(new WeakReference<>(frame),new WeakReference<>(vehicle),AircraftStreamingMotion.revision(vehicle)));}
  catch(Exception e){AircraftRender.failure("aircraft temporal capture",e);captures.remove(scene);}
 }
 public static void aligned(Object frame){synchronized(aligned){aligned.add(AircraftRender.get(frame,"scene"));}}
 public static boolean active(Object scene){
  Capture c=captures.get(scene);Object frame=c==null?null:c.frame.get();
  return frame!=null&&c.owner.get()!=null&&AircraftCameraFrame.active(frame);
 }
 public static boolean render(Object scene) {
  Capture c=captures.get(scene);Object frame=c==null?null:c.frame.get();BaseVehicle owner=c==null?null:c.owner.get();
  if(frame==null || owner==null || !AircraftCameraFrame.active(frame)){previous.remove();return false;}
  boolean model;synchronized(aligned){model=aligned.contains(scene);}
  boolean third=(Boolean)AircraftRender.get(AircraftRender.get(frame,"cameraShot"),"on");
  Presented old=previous.get();boolean cut=old==null || old.owner.get()!=owner || old.revision!=c.revision || old.third!=third || old.model!=model;
  previous.set(new Presented(new WeakReference<>(owner),c.revision,third,model));
  // Preserve cuts requested by Viewpoint itself. Its TemporalPass propagates this
  // to previousValid/historyValid and VendorInputs -> FrameGenPass reset.
  if(cut)AircraftRender.put(scene,"cameraCut",true);
  return cut;
 }
}
