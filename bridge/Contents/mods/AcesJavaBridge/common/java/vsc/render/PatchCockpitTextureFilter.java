package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.render.DrawSources",methodName="bind",strictMatch=true)
public class PatchCockpitTextureFilter {
 @Patch.OnExit public static void exit(@Patch.This Object pass,@Patch.Argument(0) int unit,@Patch.Argument(1) int index) {
  try{AircraftCockpitFilter.bound(pass,unit,index);}catch(Throwable t){AircraftRender.failure("cockpit texture filtering",t);}
 }
}
