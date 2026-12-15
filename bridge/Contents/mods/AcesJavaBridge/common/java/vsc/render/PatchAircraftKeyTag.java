package vsc.render;
import zombie.ui.TextDrawObject;
import me.zed_0xff.zombie_buddy.Patch;
@Patch(className="zombie.ui.TextDrawObject",methodName="ReadString",strictMatch=true)
public class PatchAircraftKeyTag {
 @Patch.OnEnter public static void enter(@Patch.This TextDrawObject target,@Patch.Argument(value=0,readOnly=false) String text){
  try{text=AircraftKeyTag.replace(target,text);}catch(Throwable t){AircraftRender.failure("aircraft keycard indicator",t);}
 }
}
