package vsc.render;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import zombie.core.skinnedmodel.model.VertexBufferObject;
import zombie.iso.IsoDepthHelper;
import zombie.vehicles.BaseVehicle;
/** Keep seated crew in the aircraft's depth frame; never changes world/seat/physics state. */
public final class PilotRender {
 private PilotRender() {}
 private static boolean applies(ModelSlotRenderData data) {
  return data.inVehicle && data.character!=null && !data.renderToTexture
    && !AircraftRender.viewpointEnabled() && AircraftRender.aircraft(data.character)!=null;
 }
 private static float rootDepth(ModelSlotRenderData data,float height) {
  return IsoDepthHelper.getSquareDepthData(
    (int)Math.floor(AircraftRender.number(data,"camCharacterX")),
    (int)Math.floor(AircraftRender.number(data,"camCharacterY")),
    data.x,data.y,height/AircraftRender.HEIGHT_SCALE).depthStart;
 }
 public static void align(ModelSlotRenderData data) {
  if(!applies(data))return;
  float height=data.centerOfMassY+BaseVehicle.centerOfMassMagic;
  float shown=AircraftIsoView.heightFor(AircraftRender.aircraft(data.character),height);
  data.squareDepth=rootDepth(data,shown);
  data.centerOfMassY-=height-shown;
  // Native vehicles subtract their logical storey; characters otherwise add it twice.
  data.centerOfMassY-=data.z*AircraftRender.HEIGHT_SCALE;
 }
 public static void alignCamera(ModelSlotRenderData data) {
  if(!applies(data))return;
  // CharacterModelCameraBegin has now applied captured rotation, seat translation and 1.5 scale.
  // Invert just the seat translation/scale to sample the aircraft root in that SAME matrix.
  // Native targetDepth subtracts the seat origin next: this delta makes its anchor identical
  // to the vehicle's, leaving geometry to occlude normally (plus the stock character bias).
  float seat=VertexBufferObject.getDepthValueAt(0,0,0);
  float root=VertexBufferObject.getDepthValueAt(-data.inVehicleX/1.5f,-data.inVehicleY/1.5f,data.inVehicleZ/1.5f);
  float height=data.centerOfMassY+BaseVehicle.centerOfMassMagic+data.z*AircraftRender.HEIGHT_SCALE;
  float depth=rootDepth(data,height)+(seat-root)*.5f;
  if(!Float.isFinite(depth))throw new IllegalStateException("Non-finite seated camera depth");
  // Recompute from captured fields: outlines and a second draw must not accumulate the delta.
  data.squareDepth=depth;
 }
}
