package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
import zombie.core.math.PZMath;
/** Keep the stock 2-D passenger-facing API valid when an aircraft points vertically. */
@Patch(className="zombie.characters.IsoGameCharacter",methodName="setForwardDirection",strictMatch=true)
public class PatchPilotDirection {
 @Patch.OnEnter public static void enter(@Patch.This IsoGameCharacter player,@Patch.Argument(value=0,readOnly=false) float x,@Patch.Argument(value=1,readOnly=false) float y){
  if(AircraftRender.aircraft(player)==null || (Float.isFinite(x+y) && !PZMath.equal((float)Math.hypot(x,y),0f)))return;
  float lastX=player.getForwardDirectionX(),lastY=player.getForwardDirectionY();
  if(!Float.isFinite(lastX+lastY) || PZMath.equal((float)Math.hypot(lastX,lastY),0f)){lastX=0;lastY=1;}
  x=lastX;y=lastY;
 }
}
