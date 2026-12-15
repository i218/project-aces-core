package vsc.render;
import java.util.concurrent.ConcurrentHashMap;
import zombie.inventory.InventoryItem;
import zombie.inventory.types.InventoryContainer;
import se.krka.kahlua.integration.annotations.LuaMethod;
/** Opt-in aircraft salvage containers. Ordinary portable bags keep native limits. */
public final class AircraftCargoCapacity {
 private AircraftCargoCapacity(){}
 private record Spec(int capacity,double litres,double units,String quality,boolean homemade){}
 private static final ConcurrentHashMap<String,Spec> items=new ConcurrentHashMap<>();
 @LuaMethod(name="VSCRegisterCargoContainer",global=true)
 public static void register(String item,double capacity,double litres,double units,String quality,boolean homemade){
  if(item==null || item.length()>160 || quality==null || quality.length()>80 || !Double.isFinite(capacity+litres+units)
      || capacity<0 || capacity>1000 || litres<0 || litres>10000 || units<=0 || units>10)throw new IllegalArgumentException("Invalid cargo container");
  items.put(item,new Spec((int)capacity,litres,units,quality,homemade));
 }
 public static Integer capacity(InventoryItem item){
  if(!(item instanceof InventoryContainer))return null;
  Spec s=items.get(item.getFullType());if(s==null)return null;
  if(!s.homemade)return s.capacity;
  Object raw=item.getModData().rawget(s.quality);double q=raw instanceof Number n?n.doubleValue():50;
  if(!Double.isFinite(q))q=50;q=Math.max(50,Math.min(90,q));
  return Math.min(1000,(int)Math.floor(s.litres*(.45+(q-50)*.005)*s.units));
 }
}
