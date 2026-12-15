package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="vptw.Tracks",methodName="wheels",strictMatch=true)
public class PatchAircraftTrackWheels {
 @Patch.OnExit public static void exit(@Patch.Argument(0) float x,@Patch.Argument(1) float y,@Patch.Argument(2) float fx,@Patch.Argument(3) float fy,@Patch.Argument(4) float width,@Patch.Argument(5) float length,@Patch.Return(readOnly=false) float[] points){points=AircraftWheelTracks.wheels(points);}
}
