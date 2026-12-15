package vsc.render;
import org.joml.Matrix3f;
import org.joml.Vector3f;
import zombie.iso.IsoObject;
import zombie.iso.objects.IsoTree;
import zombie.scripting.objects.VehicleScript;
import zombie.vehicles.BaseVehicle;
/** Reject vertically separated plant hits before native 2-D damage/slowdown callbacks.
 * Buildings, unknown objects and Bullet physical contacts keep their native paths.
 */
public final class AircraftCollision {
 private AircraftCollision() {}
 public static float lowest(BaseVehicle vehicle) {
  VehicleScript script=vehicle.getScript();float low=Float.POSITIVE_INFINITY;
  Matrix3f basis=vehicle.jniTransform.basis;
  for(int i=0;i<script.getPhysicsShapeCount();i++) {
   VehicleScript.PhysicsShape shape=script.getPhysicsShape(i);
   Vector3f offset=basis.transform(new Vector3f(shape.offset));
   Matrix3f axes=new Matrix3f(basis).rotateXYZ((float)Math.toRadians(shape.rotate.x),(float)Math.toRadians(shape.rotate.y),(float)Math.toRadians(shape.rotate.z));
   float radius=shape.type==1 ? Math.abs(axes.m01())*shape.extents.x/2+Math.abs(axes.m11())*shape.extents.y/2+Math.abs(axes.m21())*shape.extents.z/2 : shape.radius;
   low=Math.min(low,vehicle.jniTransform.origin.y+offset.y-radius);
  }
  // Gear is currently permanently deployed; include all three wheel envelopes as well.
  for(int i=0;i<script.getWheelCount();i++) {
   VehicleScript.Wheel wheel=script.getWheel(i);
   Vector3f offset=basis.transform(new Vector3f(wheel.offset));
   low=Math.min(low,vehicle.jniTransform.origin.y+offset.y-wheel.radius-script.getSuspensionRestLength());
  }
  if(!Float.isFinite(low)) {
   Vector3f e=script.getExtents();
   low=vehicle.jniTransform.origin.y-(Math.abs(basis.m01())*e.x+Math.abs(basis.m11())*e.y+Math.abs(basis.m21())*e.z)/2;
  }
  return low;
 }
 public static float vegetationHeight(IsoObject object) {
  // PZ trees are sprites, not surveyed 3-D crowns: conservative, pack-independent envelope.
  if(object instanceof IsoTree tree)return Math.max(2,tree.getSize())*AircraftRender.HEIGHT_SCALE;
  if(object.isBush())return 1;
  if(object.getSprite()!=null) {
   String tiles=object.getSprite().tilesetName;
   if("d_generic_1".equalsIgnoreCase(tiles)||"d_plants_1".equalsIgnoreCase(tiles))return 1;
  }
  return Float.NaN;
 }
 public static boolean separated(BaseVehicle vehicle,IsoObject object) {
  if(!AircraftSpeed.registered(vehicle)||object==null||object.getSquare()==null)return false;
  // The Lua scanner has already reviewed this individual aircraft's envelope.
  if(vehicle.getScript().getExtents().x<0 && vehicle.getScript().getExtents().z<0)return true;
  float height=vegetationHeight(object);
  if(!Float.isFinite(height))return false;
  float top=object.getSquare().getZ()*AircraftRender.HEIGHT_SCALE+height;
  return lowest(vehicle)>top+.25f;
 }
}
