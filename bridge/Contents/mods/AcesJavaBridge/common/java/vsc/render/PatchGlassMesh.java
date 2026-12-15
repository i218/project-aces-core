package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.skinnedmodel.shader.Shader;
@Patch(className="zombie.core.skinnedmodel.model.ModelMesh",methodName="Draw",strictMatch=true)
public class PatchGlassMesh {
 @Patch.OnEnter public static void enter(@Patch.Argument(0) Shader shader,@Patch.Local("vscGlass") boolean active){active=AircraftGlass.begin(shader);}
 @Patch.OnExit(onThrowable=Throwable.class) public static void exit(@Patch.Local("vscGlass") boolean active){AircraftGlass.end(active);}
}
