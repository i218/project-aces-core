package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="zombie.core.skinnedmodel.model.WorldItemAtlas$ItemTexture",methodName="getRenderX",strictMatch=true)
public class PatchAircraftGroundMaskX {
 @Patch.OnExit public static void exit(@Patch.This Object texture,@Patch.Argument(0) float origin,@Patch.Return(readOnly=false) float value){value=AircraftGroundOutline.position(texture,origin,value);}
}
