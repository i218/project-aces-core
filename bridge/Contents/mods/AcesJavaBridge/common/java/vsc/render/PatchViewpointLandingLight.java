package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter.TorchInfo;
/** Bind registered aircraft lamps to the queued model pose and frame origin. */
@Patch(className="viewpoint.light.Torches",methodName="write",strictMatch=true)
public class PatchViewpointLandingLight {
 @Patch.OnExit public static void exit(@Patch.Argument(0) Object scene,@Patch.Argument(1) TorchInfo info,@Patch.Argument(2) Object frame){
  try{AircraftLandingLight.write(scene,info,frame);}catch(Throwable t){AircraftRender.failure("Viewpoint aircraft lamp snapshot",t);}
 }
}
