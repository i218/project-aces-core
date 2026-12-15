package vsc.render;
import java.util.*;
import zombie.characters.*;
import zombie.ui.TextDrawObject;
/** Replace only the native owned-aircraft key suffix, never the global key art. */
public final class AircraftKeyTag {
 private AircraftKeyTag(){}
 private static final ThreadLocal<Deque<IsoGameCharacter>> owners=ThreadLocal.withInitial(ArrayDeque::new);
 public static void enter(IsoGameCharacter player){owners.get().push(player);}
 public static void exit(){var stack=owners.get();if(!stack.isEmpty())stack.pop();if(stack.isEmpty())owners.remove();}
 public static String replace(TextDrawObject target,String text)throws Exception {
  var stack=owners.get();var owner=stack.peek();
  if(!(owner instanceof IsoPlayer player) || text==null || !text.contains("media/ui/CarKey.png"))return text;
  var v=player.getNearVehicle();
  if(!AircraftSpeed.registered(v) || player.getVehicle()!=null || player.getInventory().haveThisKeyId(v.getKeyId())==null)return text;
  // TextDrawObject's whitelisted chat icons use their natural pixel dimensions.
  // Keep the inventory icon separate: its 64px canvas is much larger than CarKey.
  String image="media/ui/VSCAircraftKeyTag.png";
  var field=TextDrawObject.class.getDeclaredField("validImages");field.setAccessible(true);String[] images=(String[])field.get(target);
  if(images==null)images=new String[0];
  if(Arrays.stream(images).noneMatch(image::equals)){var next=Arrays.copyOf(images,images.length+1);next[images.length]=image;target.setValidImages(next);}
  return text.replaceAll("\\[img=media/ui/CarKey\\.png(?=[,\\]])","[img="+image);
 }
}
