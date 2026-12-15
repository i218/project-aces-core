package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.render.ModelDraws",methodName="material")
public class PatchViewpointGlass {
 @Patch.OnExit public static void exit(@Patch.This Object draws,@Patch.Argument(0) int index){try{AircraftGlass.viewpoint(draws,index);}catch(Throwable t){AircraftRender.failure("Viewpoint canopy glass",t);}}
}
