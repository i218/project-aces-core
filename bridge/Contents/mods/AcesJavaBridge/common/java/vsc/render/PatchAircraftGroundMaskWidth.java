package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="zombie.core.skinnedmodel.model.WorldItemAtlas$ItemTexture",methodName="getRenderWidth",strictMatch=true)
public class PatchAircraftGroundMaskWidth {
 @Patch.OnExit public static void exit(@Patch.This Object texture,@Patch.Return(readOnly=false) float value){value=AircraftGroundOutline.size(texture,value);}
}
