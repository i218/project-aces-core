package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
import org.joml.Matrix4f;
import org.joml.Quaternionf;
import org.joml.Vector3f;
import zombie.iso.IsoWorld;
@Patch(className="viewpoint.models.VehicleTilt",methodName="onRelief")
public class PatchRelief {
 public static float weight(BaseVehicle vehicle,float x,float y,float z) {
  if(vehicle.getScript()==null || IsoWorld.instance==null || IsoWorld.instance.currentCell==null || vehicle.jniTransform.basis.m11()<.7f)return 0;
  int level=(int)Math.floor(z);
  for(int floor=level;floor>=level-2;floor--) {
   var square=IsoWorld.instance.currentCell.getGridSquare((int)Math.floor(x),(int)Math.floor(y),floor);
   if(square==null || !square.TreatAsSolidFloor() || square.isWaterSquare() && !square.hasFloorOverWater())continue;
   float reach=0;
   for(int i=0;i<vehicle.getScript().getWheelCount();i++) {
    var wheel=vehicle.getScript().getWheel(i);
    float bottom=vehicle.jniTransform.basis.transform(new Vector3f(wheel.offset)).y-wheel.radius-vehicle.getScript().getSuspensionRestLength();
    reach=Math.max(reach,-bottom);
   }
   float gap=(z-floor)*AircraftRender.HEIGHT_SCALE-reach;
   if(reach<=0 || gap>2 || gap<-.6f)return 0;
   // Gear state belongs to the pack; find the shared state contract, never a
   // particular aircraft's part ID. This walk runs only within ground reach.
   for(int i=0;i<vehicle.getPartCount();i++) {
    var part=vehicle.getPartByIndex(i);var data=part.getModData().rawget("VSCRetractableGear");
    if(data instanceof se.krka.kahlua.vm.KahluaTable table) {
     Object p=table.rawget("position");if(Boolean.FALSE.equals(table.rawget("down")) || p instanceof Number n && n.doubleValue()<.999)return 0;
    }
   }
   float t=Math.max(0,Math.min(1,(2-gap)/1.8f));return t*t*(3-2*t);
  }
  return 0;
 }
 public static Matrix4f blend(Matrix4f original,Matrix4f terrain,float amount) {
  if(amount<=0)return original;if(amount>=1)return terrain;
  Vector3f a=original.getTranslation(new Vector3f()),b=terrain.getTranslation(new Vector3f());
  Quaternionf qa=original.getUnnormalizedRotation(new Quaternionf()).normalize(),qb=terrain.getUnnormalizedRotation(new Quaternionf()).normalize();
  return new Matrix4f().translation(a.lerp(b,amount)).rotate(qa.slerp(qb,amount)).scale(original.getScale(new Vector3f()));
 }
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(2) BaseVehicle vehicle){return AircraftRender.profile(vehicle)!=null;}
 @Patch.OnExit public static void exit(@Patch.Argument(0) Matrix4f matrix,@Patch.Argument(1) Object frame,@Patch.Argument(2) BaseVehicle vehicle,@Patch.Argument(3) float x,@Patch.Argument(4) float y,@Patch.Return(readOnly=false) Matrix4f result){
  if(AircraftRender.profile(vehicle)==null)return;
  result=matrix;
  try {
   Object relief=AircraftRender.get(AircraftRender.get(frame,"scene"),"relief");
   if(relief!=null){
    float height=((Number)relief.getClass().getMethod("scene",double.class,double.class).invoke(relief,(double)x,(double)y)).floatValue();
    // Like native onRelief, lift the caller's matrix in place. VehicleCapture.placed
    // and ModelCapture discard the return value and keep using their static place
    // matrix; a fresh copy would leave the aircraft at the camera's terrain datum.
    if(Float.isFinite(height))matrix.translateLocal(0,height,0);
   }
   // Native attitude plus per-wheel terrain support owns the aircraft's rotation.
   // Car visual tilt must not paste a flying aircraft onto the hillside.
  }catch(Throwable error){AircraftRender.failure("aircraft relief placement",error);}
 }
}
