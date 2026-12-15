package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.BaseVehicle;
/** Correct actual Viewpoint vehicle beams after the car's spot records are copied. */
@Patch(className="viewpoint.light.Headlights",methodName="car",strictMatch=true)
public class PatchViewpointAircraftSpots {
 @Patch.OnEnter public static void enter(@Patch.Argument(0) Object frame,@Patch.Argument(1) BaseVehicle vehicle,@Patch.Argument(value=2,readOnly=false) float distance,@Patch.Argument(3) boolean own,@Patch.Local("vscFirstSpot") int first){if(AircraftRender.profile(vehicle)!=null)distance=0;first=-1;if(AircraftRender.profile(vehicle)!=null)try{first=AircraftLandingLight.spotStart(frame);}catch(Throwable t){AircraftRender.failure("Viewpoint aircraft spot start",t);}}
 @Patch.OnExit public static void exit(@Patch.Argument(0) Object frame,@Patch.Argument(1) BaseVehicle vehicle,@Patch.Local("vscFirstSpot") int first){
  if(first>=0)try{AircraftLandingLight.spots(frame,vehicle,first);}catch(Throwable t){AircraftRender.failure("Viewpoint aircraft spot snapshot",t);}
 }
}
