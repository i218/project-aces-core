package vsc.render;
import zombie.inventory.ItemContainer;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="zombie.inventory.ItemContainer",methodName="getCapacity",strictMatch=true)
public class PatchAircraftCargoCapacity {
 @Patch.OnExit public static void exit(@Patch.This ItemContainer container,@Patch.Return(readOnly=false) int value){
  Integer capacity=AircraftCargoCapacity.capacity(container.getContainingItem());if(capacity!=null)value=capacity;
 }
}
