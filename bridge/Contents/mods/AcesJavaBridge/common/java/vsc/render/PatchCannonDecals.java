package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.render.WorldRenderer",methodName="drawTranslucent",strictMatch=true)
public class PatchCannonDecals {
 @Patch.OnExit public static void exit(@Patch.Argument(0) Object scene){CannonDecals.draw(scene);CannonTracers.draw(scene);WorldParticleRender.draw(scene);}
}
