package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
@Patch(className="vptw.Tracks",methodName="vehicle",strictMatch=true)
public class PatchAircraftTrackScope {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) BaseVehicle v,@Patch.Argument(1) float viewX,@Patch.Argument(2) float viewY,@Patch.Local("vscTrackScope") Object scope){
  AircraftWheelTracks.Scope s=AircraftWheelTracks.begin(v);scope=s;return s.skip();
 }
 @Patch.OnExit(onThrowable=Throwable.class) public static void exit(@Patch.Local("vscTrackScope") Object scope){AircraftWheelTracks.end(scope);}
}
