package vsc.render;
import zombie.characters.IsoPlayer;
import zombie.vehicles.BaseVehicle;
import zombie.input.Mouse;
/** Scoped input bridge. Released cursor and menus retain their wheel events. */
public final class AircraftCameraInput {
 private AircraftCameraInput() {}
 public static BaseVehicle active(boolean captured) throws Exception {
  if(!AircraftRender.viewpointEnabled())return null;
  Class<?> view=Class.forName("viewpoint.core.View");
  if(!view.getField("thirdPerson").getBoolean(null)
    || Class.forName("viewpoint.input.FreeCam").getField("active").getBoolean(null))return null;
  if(captured && !Class.forName("viewpoint.input.Look").getField("captured").getBoolean(null))return null;
  return AircraftRender.aircraft(IsoPlayer.getInstance());
 }
 public static void wheel() throws Exception {
  BaseVehicle vehicle=active(true);
  if(vehicle==null)return;
  if((Boolean)Class.forName("viewpoint.platform.SettingsWindow").getMethod("shown").invoke(null))return;
  if(vehicle!=null && !zombie.core.Core.getInstance().isDoingTextEntry())consumeWheel(vehicle);
 }
 public static void consumeWheel(BaseVehicle vehicle) {
  int delta=Mouse.wheelDelta;
  // LWJGL typically reports one physical notch as 120 units.
  if(Math.abs((long)delta)>=120)delta/=120;
  if(AircraftChase.zoom(vehicle,delta))Mouse.wheelDelta=0;
 }
 public static boolean behind(zombie.characters.IsoGameCharacter player,boolean third) throws Exception {
  if(AircraftRender.aircraft(player)==null || !AircraftRender.viewpointEnabled()
    || Class.forName("viewpoint.input.FreeCam").getField("active").getBoolean(null))return false;
  Class.forName("viewpoint.input.Look").getMethod("behind",float.class,float.class,boolean.class)
    .invoke(null,Float.NaN,Float.NaN,false);
  return true;
 }
 public static boolean recenter() throws Exception {
  BaseVehicle vehicle=active(true);
  return vehicle!=null && AircraftChase.recenter(vehicle);
 }
}
