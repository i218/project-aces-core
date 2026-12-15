package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import org.joml.Matrix4f;
/** Final camera consistency and one-shot temporal invalidation before renderer history is read. */
@Patch(className="viewpoint.render.WorldRenderer",methodName="begin",strictMatch=true)
public class PatchCameraRendered {
 @Patch.OnEnter public static void enter(@Patch.Argument(0) Object scene,@Patch.Argument(3) Matrix4f view,
   @Patch.Argument(value=4,readOnly=false) float x,@Patch.Argument(value=5,readOnly=false) float y,@Patch.Argument(value=6,readOnly=false) float z) {
  AircraftExhaustLight.render(scene);
  try{AircraftTemporal.render(scene);float[] eye={x,y,z};if(AircraftChase.finalView(scene,view,eye) || AircraftCockpit.finalView(scene,view,eye)){x=eye[0];y=eye[1];z=eye[2];}CannonView.capture(scene,view);AircraftWeather.apply(scene);AircraftModelMotion.prepare(scene);AircraftTelemetry.rendered(scene,view,x,y,z);}catch(Throwable t){AircraftRender.failure("final aircraft camera telemetry",t);}
 }
}
