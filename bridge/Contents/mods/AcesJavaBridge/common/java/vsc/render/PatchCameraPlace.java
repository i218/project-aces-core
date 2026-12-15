package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="viewpoint.camera.CameraView",methodName="place")
public class PatchCameraPlace {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.AllArguments Object[] args,@Patch.Local("vscChaseHandled") boolean handled) {
  try{
   if(args.length==4 && args[1] instanceof Float yaw && args[2] instanceof Float pitch && args[3] instanceof float[] out)
    handled=AircraftChase.place(args[0],yaw,pitch,out);
   else if(args.length==5 && args[2] instanceof Float yaw && args[3] instanceof Float pitch && args[4] instanceof float[] out)
    handled=AircraftChase.place(args[0],args[1],yaw,pitch,out);
   return handled;
  }catch(Throwable t){AircraftRender.failure("aircraft chase placement",t);return false;}
 }
 @Patch.OnExit public static void exit(@Patch.Local("vscChaseHandled") boolean handled,@Patch.Return(readOnly=false) boolean result){if(handled)result=true;}
}
