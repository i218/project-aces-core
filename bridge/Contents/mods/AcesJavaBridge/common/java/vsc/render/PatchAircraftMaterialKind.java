package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.skinnedmodel.shader.Shader;
/** Core shader contract: literal source colours, no random automotive paint. */
@Patch(className="viewpoint.models.VehicleCapture",methodName="kind",strictMatch=true)
public class PatchAircraftMaterialKind {
 @Patch.OnExit public static void exit(@Patch.Argument(0) Shader shader,@Patch.Return(readOnly=false) int result) {
  String name=shader==null?null:shader.getName();
  // Installed Viewpoint VehicleMaterials.NO_PAINT == 2; this is a material
  // kind, not an extra bit to OR into a multi-UV vehicle kind.
  if(name!=null && name.startsWith("vsc_"))result=2;
 }
}
