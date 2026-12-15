package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoPlayer;
import zombie.iso.fboRenderChunk.FBORenderLevels;
/** B42.21 floor buffers cover -32..31, independently of aircraft altitude. */
@Patch(className="zombie.iso.fboRenderChunk.FBORenderLevels",methodName="isOnScreen",strictMatch=true)
public class PatchAircraftRenderLevel {
 public static boolean outsideAircraftFloor(FBORenderLevels levels,int level){
  if(level>=-32 && level<=31)return false;
  int index=levels.getPlayerIndex();
  IsoPlayer player=index>=0 && index<IsoPlayer.players.length?IsoPlayer.players[index]:null;
  return player!=null && AircraftSpeed.registered(player.getVehicle());
 }
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.This FBORenderLevels levels,@Patch.Argument(0) int level,
     @Patch.Local("vscUnsupportedFloor") boolean unsupported){
  unsupported=outsideAircraftFloor(levels,level);return unsupported;
 }
 @Patch.OnExit public static void exit(@Patch.Local("vscUnsupportedFloor") boolean unsupported,@Patch.Return(readOnly=false) boolean visible){
  if(unsupported)visible=false;
 }
}
