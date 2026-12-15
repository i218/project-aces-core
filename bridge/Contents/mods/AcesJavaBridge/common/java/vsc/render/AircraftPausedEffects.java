package vsc.render;
import java.lang.ref.WeakReference;
import java.util.*;
import org.joml.Matrix4f;
import zombie.core.skinnedmodel.model.ModelInstance;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import zombie.core.skinnedmodel.model.VehicleModelInstance;
import zombie.core.skinnedmodel.model.VehicleSubModelInstance;
import zombie.core.skinnedmodel.model.ModelInstanceRenderData;
import zombie.vehicles.BaseVehicle;
/** Keep exhaust and internal fire attached to the captured airframe while paused. */
public final class AircraftPausedEffects {
 private AircraftPausedEffects() {}
 private record Pose(WeakReference<BaseVehicle> owner,WeakReference<Object> mesh,Matrix4f relative) {}
 private static final Map<ModelInstance,Pose> poses=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<BaseVehicle,Map<Object,Pose>> parts=Collections.synchronizedMap(new WeakHashMap<>());
 /** Rebuild from the captured root and frozen script pose, not a possibly stale
     child's last world transform. Match native updateTransform's non-wheel path. */
 private static Matrix4f anchored(ModelInstanceRenderData root,ModelInstanceRenderData data,BaseVehicle vehicle) {
  if(!(data.modelInstance instanceof VehicleSubModelInstance sub) || sub.modelInfo==null
      || sub.modelInfo.wheelIndex!=-1 || sub.modelInfo.scriptModel==null || root.model==null || root.model.mesh==null)return null;
  var script=vehicle.getScript();var body=script==null?null:script.getModel();var leaf=sub.modelInfo.scriptModel;
  if(body==null || leaf.attachmentNameParent!=null || leaf.attachmentNameSelf!=null)return null;
  var bo=body.getOffset();var br=body.getRotate();float scale=script.getModelScale(),bodyScale=scale*root.modelInstance.scale;
  float bx=root.modelInstance.modelScript!=null && root.modelInstance.modelScript.invertX?-1:1;
  float rad=(float)Math.PI/180;
  Matrix4f nativeBody=new Matrix4f().translation(-bo.x,bo.y,bo.z).rotateXYZ(br.x*rad,br.y*rad,br.z*rad).scale(bodyScale*bx,bodyScale,bodyScale);
  ModelInstanceRenderData.postMultiplyMeshTransform(nativeBody,root.model.mesh);
  if(!nativeBody.isFinite() || Math.abs(nativeBody.determinant())<1e-8f)return null;
  var o=leaf.getOffset();var r=leaf.getRotate();var ms=data.modelInstance.modelScript;
  float s=leaf.scale*ms.scale,x=ms.invertX?-1:1;
  Matrix4f result=new Matrix4f(root.xfrm).mul(nativeBody.invert()).translate(-bo.x,bo.y,bo.z).scale(scale)
      .translate(-o.x,o.y,o.z).rotateXYZ(r.x*rad,-r.y*rad,-r.z*rad).scale(s*x,s,s);
  ModelInstanceRenderData.postMultiplyMeshTransform(result,data.model.mesh);
  return result.isFinite()?result:null;
 }
 public static void capture(ModelSlotRenderData slot,BaseVehicle vehicle,boolean paused) {
  if(AircraftRender.profile(vehicle)==null || slot==null || slot.modelData.isEmpty())return;
  var root=slot.modelData.get(0);
  if(!(root.modelInstance instanceof VehicleModelInstance) || root.xfrm==null || !root.xfrm.isFinite()
      || Math.abs(root.xfrm.determinant())<1e-8f)return;
  Matrix4f inverse=paused?null:new Matrix4f(root.xfrm).invert();
  for(var data:slot.modelData) {
   ModelInstance instance=data.modelInstance;
   if(instance==null || instance.modelScript==null || data.xfrm==null || data.model==null
       || !"vsc_exhaust".equals(instance.modelScript.getShaderName()))continue;
   if(paused) {
    Matrix4f attached=anchored(root,data,vehicle);
    if(attached!=null){data.xfrm.set(attached);continue;}
    Pose previous=poses.get(instance);
    Object part=instance instanceof zombie.core.skinnedmodel.model.VehicleSubModelInstance sub && sub.modelInfo!=null?sub.modelInfo.part:null;
    if((previous==null || previous.owner.get()!=vehicle || previous.mesh.get()!=data.model.mesh) && part!=null){
     Map<Object,Pose> saved=parts.get(vehicle);previous=saved==null?null:saved.get(part);
    }
    if(previous!=null && previous.owner.get()==vehicle && previous.mesh.get()==data.model.mesh)
     root.xfrm.mul(previous.relative,data.xfrm);
   } else if(data.xfrm.isFinite()) {
    Pose pose=new Pose(new WeakReference<>(vehicle),new WeakReference<>(data.model.mesh),new Matrix4f(inverse).mul(data.xfrm));
    poses.put(instance,pose);
    if(instance instanceof zombie.core.skinnedmodel.model.VehicleSubModelInstance sub && sub.modelInfo!=null && sub.modelInfo.part!=null)
     parts.computeIfAbsent(vehicle,k->new WeakHashMap<>()).put(sub.modelInfo.part,pose);
   }
  }
 }
}
