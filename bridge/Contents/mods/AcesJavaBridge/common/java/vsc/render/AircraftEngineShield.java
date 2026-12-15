package vsc.render;
import java.util.concurrent.ConcurrentHashMap;
import java.util.Set;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.vehicles.*;
/** Only damage() is intercepted: replication, loading, repair and admin setters stay native. */
public final class AircraftEngineShield {
 private AircraftEngineShield(){}
 private static final ConcurrentHashMap<String,String> profiles=new ConcurrentHashMap<>();
 private static final Set<String> overflowProfiles=ConcurrentHashMap.newKeySet();
 private static final Set<String> fullProfiles=ConcurrentHashMap.newKeySet();
 private static final ThreadLocal<Impact> impact=new ThreadLocal<>();
 private record Impact(BaseVehicle vehicle,VehiclePart engine,VehiclePart shield,Object item,boolean protectedAtStart,Impact parent){}
 @LuaMethod(name="VSCSetAircraftFullEngineShield",global=true)
 public static void full(String script,boolean enabled){if(script==null || !script.startsWith("Base."))throw new IllegalArgumentException("Invalid aircraft");if(enabled)fullProfiles.add(script);else fullProfiles.remove(script);}
 public static void begin(BaseVehicle v){
  if(v==null || v.getScript()==null || !fullProfiles.contains(v.getScript().getFullName()))return;
  String id=profiles.get(v.getScript().getFullName()+"|Engine");
  VehiclePart shield=id==null?null:v.getPartById(id),engine=v.getPartById("Engine");
  impact.set(new Impact(v,engine,shield,shield==null?null:shield.getInventoryItem(),shield!=null && shield.getInventoryItem()!=null && shield.getCondition()>0,impact.get()));
 }
 public static void end(BaseVehicle v){Impact s=impact.get();if(s!=null && s.vehicle==v){if(s.parent==null)impact.remove();else impact.set(s.parent);}}
 @LuaMethod(name="VSCRegisterAircraftEngineShield",global=true)
 public static void register(String script,String part){if(script==null || !script.startsWith("Base.") || part==null || part.equals("Engine"))throw new IllegalArgumentException("Invalid engine shield");profiles.put(script+"|Engine",part);}
 @LuaMethod(name="VSCRegisterAircraftFuelShield",global=true)
 public static void registerFuel(String script,String part){if(script==null || !script.startsWith("Base.") || part==null || part.equals("GasTank"))throw new IllegalArgumentException("Invalid fuel shield");profiles.put(script+"|GasTank",part);}
 @LuaMethod(name="VSCRegisterAircraftPartArmour",global=true)
 public static void registerPart(String script,String target,String shield){
  if(script==null || !script.startsWith("Base.") || target==null || shield==null || target.equals(shield) || target.equals("Engine") || target.equals("GasTank"))throw new IllegalArgumentException("Invalid component armour");
  String key=script+"|"+target;profiles.put(key,shield);overflowProfiles.add(key);
 }
 public static int damage(VehiclePart engine,int amount){
  BaseVehicle v=engine.getVehicle();if(amount<=0 || v==null)return amount;
  String id=profiles.get(v.getScript().getFullName()+"|"+engine.getId());if(id==null)return amount;
  VehiclePart shield=v.getPartById(id);
  Impact scope=impact.get();
  if(engine.getId().equals("Engine") && scope!=null && scope.vehicle==v && scope.engine==engine && scope.shield==shield
      && scope.protectedAtStart && shield!=null && shield.getInventoryItem()==scope.item){
   if(shield.getCondition()>0)shield.damage(amount);
   return 0;
  }
  if(shield==null || shield.getInventoryItem()==null || shield.getCondition()<=0)return amount;
  if(overflowProfiles.contains(v.getScript().getFullName()+"|"+engine.getId())){
   int absorbed=Math.min(amount,shield.getCondition());shield.damage(absorbed);return amount-absorbed;
  }
  shield.damage(amount);return 0;
 }
}
