package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="vptw.Footprints",methodName="add",strictMatch=true)
public class PatchAircraftTrackDuplicate {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) float x,@Patch.Argument(1) float y,@Patch.Argument(2) float angle,@Patch.Argument(3) float fallen,@Patch.Argument(4) float kind,@Patch.Argument(5) float length,@Patch.Argument(6) float width,@Patch.Argument(7) float offset){
  return AircraftWheelTracks.duplicate(x,y,angle,kind,length);
 }
}
