package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
/** Cached floors are already composed; actors have not yet been submitted. */
@Patch(className="zombie.iso.fboRenderChunk.FBORenderCell",methodName="renderPlayers",strictMatch=true)
public class PatchIsoGroundPass {
 @Patch.OnEnter public static void enter(@Patch.Argument(0) int player){
  try{AircraftIsoTerrain.queue();}catch(Throwable t){AircraftRender.failure("Java isometric ground pass",t);}
 }
}
