package vsc.render;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.iso.RoomDef;
/** Scope only the house-alarm call made by a vertically separated seated player. */
public final class AircraftGroundEvents {
 private AircraftGroundEvents() {}
 private static final class Scope {IsoPlayer player;int depth=1;Scope(IsoPlayer p){player=p;}}
 private static final ThreadLocal<Scope> scope=new ThreadLocal<>();
 public static boolean clear(IsoPlayer p) {
  if(p==null || p.getCurrentSquare()==null)return false;
  var v=p.getVehicle();
  return AircraftSpeed.registered(v) && AircraftCollision.lowest(v)>(p.getCurrentSquare().getZ()+1)*AircraftRender.HEIGHT_SCALE+.5f;
 }
 public static void enter(IsoGameCharacter chr) {
  Scope current=scope.get();if(current!=null){current.depth++;return;}
  if(chr instanceof IsoPlayer p && clear(p))scope.set(new Scope(p));
 }
 public static void exit() {
  Scope current=scope.get();if(current!=null && --current.depth==0)scope.remove();
 }
 public static boolean block(RoomDef room) {
  Scope current=scope.get();
  return room!=null && current!=null && current.depth==1 && clear(current.player)
   && current.player.getCurrentSquare().getRoomDef()==room;
 }
}
