package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
@Patch(className="viewpoint.camera.ThirdPerson",methodName="capture")
public class PatchCamera {
 @Patch.OnEnter public static void enter(@Patch.Argument(0) Object frame,@Patch.Argument(2) IsoGameCharacter player){
  AircraftRender.cameraVehicle.set(AircraftRender.aircraft(player));
  try{AircraftChase.begin(frame,AircraftRender.cameraVehicle.get());}catch(Throwable t){AircraftRender.failure("aircraft chase capture",t);}
 }
 @Patch.OnExit(onThrowable=Throwable.class) public static void exit(@Patch.Argument(0) Object frame){
  try{if(AircraftRender.cameraVehicle.get()!=null && !AircraftRender.freeCamera(frame)){AircraftRender.stabilise(AircraftRender.get(frame,"cameraShot"));AircraftRender.put(AircraftRender.get(frame,"cameraShot"),"trauma",0f);AircraftRender.put(AircraftRender.get(frame,"scene"),"cameraTrauma",0f);AircraftChase.finish(frame);}}catch(Throwable t){AircraftRender.failure("camera effects",t);}finally{AircraftRender.cameraVehicle.remove();}
 }
}
