package vsc.render;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import zombie.iso.IsoDepthHelper;
import se.krka.kahlua.integration.annotations.LuaMethod;
/** Rebase captured presentation only; simulation, native occupants and save Z stay real. */
public final class AircraftIsoView {
 private AircraftIsoView(){}
 public static volatile boolean enabled=true,terrain=true;
 public static final float SAFE_METRES=24*AircraftRender.HEIGHT_SCALE;
 private record Flight(boolean grounded,long at){}
 private static final java.util.Map<zombie.vehicles.BaseVehicle,Flight> flight=java.util.Collections.synchronizedMap(new java.util.WeakHashMap<>());
 @LuaMethod(name="VSCSyncJavaIsometricFlight",global=true)
 public static void flight(zombie.vehicles.BaseVehicle vehicle,boolean grounded){if(AircraftRender.profile(vehicle)!=null)flight.put(vehicle,new Flight(grounded,System.nanoTime()));}
 public static boolean airborne(zombie.vehicles.BaseVehicle vehicle){
  Flight state=flight.get(vehicle);
  if(state!=null&&(zombie.GameTime.isGamePaused()||System.nanoTime()-state.at<1_000_000_000L))return !state.grounded;
  return AircraftRender.elevated(vehicle);
 }
 public static float heightFor(zombie.vehicles.BaseVehicle vehicle,float physical){return airborne(vehicle)?height(physical):physical;}
 public static float height(float physical){return enabled&&Float.isFinite(physical)?Math.min(physical,SAFE_METRES):physical;}
 public static double scale(double altitude){return 1/Math.max(1,Math.max(0,altitude)/120.0);}
 public static boolean active(){return enabled&&AircraftRender.javaPresentation()&&!AircraftRender.viewpointEnabled();}
 @LuaMethod(name="VSCSetJavaIsometric",global=true)
 public static void configure(boolean on,boolean ground){
  if(enabled!=on||terrain!=ground){AircraftIsoTerrain.release();AircraftIsoTerrain.retry();}enabled=on;terrain=ground;
 }
 @LuaMethod(name="VSCResetJavaIsometric",global=true)
 public static void reset(){flight.clear();AircraftIsoTerrain.release();}
 public static void slot(ModelSlotRenderData data){
  if(!active()||data.renderToTexture||!(data.object instanceof zombie.vehicles.BaseVehicle v)||AircraftRender.profile(v)==null||!airborne(v))return;
  float physical=data.centerOfMassY+zombie.vehicles.BaseVehicle.centerOfMassMagic+data.z*AircraftRender.HEIGHT_SCALE;
  if(!Float.isFinite(physical)||physical<=SAFE_METRES)return;
  float shown=height(physical);data.centerOfMassY-=physical-shown;
  data.squareDepth=IsoDepthHelper.getSquareDepthData((int)Math.floor(AircraftRender.number(data,"camCharacterX")),(int)Math.floor(AircraftRender.number(data,"camCharacterY")),data.x,data.y,shown/AircraftRender.HEIGHT_SCALE).depthStart;
 }
}
