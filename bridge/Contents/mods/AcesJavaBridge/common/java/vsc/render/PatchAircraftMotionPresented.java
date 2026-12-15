package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.render.WorldRenderer",methodName="finish",strictMatch=true)
public class PatchAircraftMotionPresented {
 @Patch.OnExit public static void exit(@Patch.Argument(0) Object scene){AircraftModelMotion.finish(scene);}
}
