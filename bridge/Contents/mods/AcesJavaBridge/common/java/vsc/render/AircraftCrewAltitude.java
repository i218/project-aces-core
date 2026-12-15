package vsc.render;
import zombie.characters.*;
import zombie.vehicles.BaseVehicle;
import se.krka.kahlua.vm.KahluaTable;
/** Physical separation for aircraft and released occupied carriers, never invisibility. */
public final class AircraftCrewAltitude {
 private AircraftCrewAltitude(){}
 public static double height(IsoPlayer p){
  if(p==null)return Double.NaN;
  BaseVehicle v=p.getVehicle();
  if(v==null)return Double.NaN;
  var part=v.getPartById("VSCBody");
  Object raw=part==null?null:part.getModData().rawget("VSCDetached");
  if(raw instanceof KahluaTable state && state.rawget("schema") instanceof Number schema && schema.intValue()==1
      && state.rawget("position") instanceof KahluaTable position
      && position.rawget("y") instanceof Number y && Double.isFinite(y.doubleValue()))return y.doubleValue();
  return AircraftSpeed.registered(v)?v.jniTransform.origin.y:Double.NaN;
 }
 public static boolean separated(IsoPlayer p,IsoZombie z){
  double h=height(p);return Double.isFinite(h)&&h-z.getZ()*AircraftRender.HEIGHT_SCALE>30;
 }
 public static boolean silent(IsoZombie z){
  if(z==null)return false;
  boolean elevated=false;
  for(int i=0;i<IsoPlayer.numPlayers;i++){
   IsoPlayer p=IsoPlayer.players[i];if(p==null || p.isDead())continue;
   if(separated(p,z)){elevated=true;continue;}
   // Preserve vocal playback for other local ground listeners.
   if(Math.hypot(p.getX()-z.getX(),p.getY()-z.getY())<=ZombieVocalsManager.SOUND_RANGE)return false;
  }
  return elevated;
 }
}
