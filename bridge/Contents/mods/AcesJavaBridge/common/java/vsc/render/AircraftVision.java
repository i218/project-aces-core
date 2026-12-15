package vsc.render;
import zombie.characters.IsoPlayer;
import zombie.vehicles.BaseVehicle;
/** Only native LOS input: never change real speed, physics or manual head look. */
public final class AircraftVision {
 private AircraftVision(){}
 public record Scope(IsoPlayer player,BaseVehicle vehicle,boolean airborne) {}
 private static final ThreadLocal<Scope> scope=new ThreadLocal<>();
 private static final StackWalker callers=StackWalker.getInstance();
 public static Scope enter(int index){
  Scope previous=scope.get();
  IsoPlayer player=index>=0 && index<IsoPlayer.players.length?IsoPlayer.players[index]:null;
  BaseVehicle vehicle=player==null?null:player.getVehicle();
  if(AircraftSpeed.registered(vehicle)){
   scope.set(new Scope(player,vehicle,AircraftRender.javaPresentation() && AircraftIsoView.airborne(vehicle)));
  }else scope.remove();
  return previous;
 }
 public static void exit(Scope previous){if(previous==null)scope.remove();else scope.set(previous);}
 public static float speed(BaseVehicle vehicle,float actual){
  // B42's lighting and visibility polygon have independent reverse-look tests.
  // Only their direct reads should see the aircraft as looking nose-forward.
  if(!(actual < -1f) || !AircraftSpeed.hasProfile(vehicle))return actual;
  boolean reverseLook=callers.walk(frames->frames.skip(2).findFirst().map(AircraftVision::isReverseLook).orElse(false));
  return reverseLook && AircraftRender.isIsometricView()?0f:actual;
 }
 private static boolean isReverseLook(StackWalker.StackFrame frame){
  String method=frame.getMethodName();
  return switch(frame.getClassName()){
   case "zombie.iso.LightingJNI" -> method.equals("updatePlayer");
   case "zombie.vispoly.VisibilityPolygon2$Drawer" -> method.equals("isDirty")
       || method.equals("calculateVisibilityPolygonNew") || method.equals("calculateVisibilityPolygonOld");
   case "zombie.iso.IsoWorld" -> method.equals("DrawPlayerCone");
   case "zombie.characters.IsoPlayer" -> method.equals("checkCanSeeClient");
   default -> false;
  };
 }
 public static float floor(IsoPlayer player,float actual){
  Scope current=scope.get();
  // While flying, sample outdoor visibility from the native terrain layer.
  // Camera height and seated characters retain their physical altitude.
  return current!=null && current.player()==player && current.airborne() && Float.isFinite(actual) && actual>=1?0:actual;
 }
}
