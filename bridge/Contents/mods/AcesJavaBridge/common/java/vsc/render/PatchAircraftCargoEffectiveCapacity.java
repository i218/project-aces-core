package vsc.render;
import zombie.characters.IsoGameCharacter;
import zombie.inventory.types.InventoryContainer;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="zombie.inventory.types.InventoryContainer",methodName="getEffectiveCapacity",strictMatch=true)
public class PatchAircraftCargoEffectiveCapacity {
 @Patch.OnExit public static void exit(@Patch.This InventoryContainer item,@Patch.Argument(0) IsoGameCharacter character,@Patch.Return(readOnly=false) int value){
  if(AircraftCargoCapacity.capacity(item)!=null)value=item.getInventory().getEffectiveCapacity(character);
 }
}
