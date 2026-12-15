package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import org.joml.Matrix4f;
@Patch(className="zombie.core.skinnedmodel.model.WorldItemAtlas$RenderJob",methodName="calcMatrices",strictMatch=true)
public class PatchAircraftGroundMaskProjection {
 @Patch.OnExit public static void exit(@Patch.This Object job,@Patch.Argument(0) Matrix4f projection,@Patch.Argument(1) Matrix4f view,@Patch.Argument(2) float x,@Patch.Argument(3) float y){AircraftGroundOutline.projection(job,projection);}
}
