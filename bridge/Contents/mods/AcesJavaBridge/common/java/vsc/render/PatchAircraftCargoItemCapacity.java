package vsc.render;
import zombie.inventory.types.InventoryContainer;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="zombie.inventory.types.InventoryContainer",methodName="getCapacity",strictMatch=true)
public class PatchAircraftCargoItemCapacity {
 @Patch.OnExit public static void exit(@Patch.This InventoryContainer item,@Patch.Return(readOnly=false) int value){
  Integer capacity=AircraftCargoCapacity.capacity(item);if(capacity!=null)value=capacity;
 }
}
