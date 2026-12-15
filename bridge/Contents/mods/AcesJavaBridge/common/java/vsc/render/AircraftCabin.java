package vsc.render;
import java.lang.ref.WeakReference;
import java.util.*;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.vehicles.BaseVehicle;
import se.krka.kahlua.integration.annotations.LuaMethod;
/** Per-occupant policy from the shared cabin/airborne state; no global immunity. */
public final class AircraftCabin {
 private AircraftCabin(){}
 private record State(WeakReference<BaseVehicle> vehicle,long at){}
 private static final Map<IsoGameCharacter,State> protectedCrew=Collections.synchronizedMap(new WeakHashMap<>());
 @LuaMethod(name="VSCSetAircraftCabinProtection",global=true)
 public static void update(IsoGameCharacter player,BaseVehicle vehicle,boolean isolated){
  if(player==null)return;
  if(!isolated || vehicle==null || player.getVehicle()!=vehicle || !AircraftSpeed.registered(vehicle)){protectedCrew.remove(player);return;}
  protectedCrew.put(player,new State(new WeakReference<>(vehicle),System.nanoTime()));
 }
 public static boolean protectedFromAmbient(IsoGameCharacter player){
  State state=protectedCrew.get(player);if(state==null)return false;
  BaseVehicle v=state.vehicle.get();
  if(v==null || player.getVehicle()!=v || !AircraftSpeed.registered(v) || System.nanoTime()-state.at>750_000_000L){protectedCrew.remove(player);return false;}
  return true;
 }
 public static boolean blockWildlife(String sound){
  if(!"MetaOwl".equals(sound) && !"MetaWolfHowl".equals(sound) && !"MetaDogBark".equals(sound))return false;
  boolean sheltered=false;
  for(int i=0;i<IsoPlayer.numPlayers;i++){
   IsoPlayer p=IsoPlayer.players[i];if(p==null || p.isDead())continue;
   if(!protectedFromAmbient(p))return false;
   sheltered=true;
  }
  return sheltered;
 }
}
