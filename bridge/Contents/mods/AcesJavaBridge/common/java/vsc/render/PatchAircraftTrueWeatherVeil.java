package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
/** Optional True Weathers 3.21 camera-local precipitation curtains, not its world climate. */
@Patch(className="vptw.WeatherVeil",methodName="frame",strictMatch=true)
public class PatchAircraftTrueWeatherVeil {
 @Patch.OnEnter(skipOn=true) public static boolean enter(@Patch.Argument(0) Object scene){
  try{
   if(!AircraftTemporal.active(scene))return false;
   var camera=CannonView.scene(scene);
   if(camera==null||AircraftWeather.precipitation(CannonView.height(scene))>0)return false;
   Class.forName("vptw.WeatherVeil").getField("drawn").setBoolean(null,false);return true;
  }catch(Throwable t){AircraftRender.failure("optional weather altitude",t);return false;}
 }
}
