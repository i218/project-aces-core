package vsc.render;
import java.lang.reflect.Field;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.core.physics.Bullet;
import zombie.vehicles.BaseVehicle;
/** Physics only: scopes the B42.21 34 m/s wheel cap to registered aircraft. */
public final class AircraftSpeed {
 private static final Set<String> scripts=ConcurrentHashMap.newKeySet();
 private static final Set<String> failures=ConcurrentHashMap.newKeySet();
 private static final Field slowFactor;
 static {try{slowFactor=BaseVehicle.class.getDeclaredField("breakingSlowFactor");slowFactor.setAccessible(true);}
  catch(ReflectiveOperationException e){throw new ExceptionInInitializerError(e);}}
 private AircraftSpeed() {}
 @LuaMethod(name="VSCClearAircraftPhysics",global=true)
 public static void clear(){scripts.clear();}
 @LuaMethod(name="VSCRegisterAircraftPhysics",global=true)
 public static boolean register(String script){
  if(script==null || !script.matches("[A-Za-z_][A-Za-z0-9_]*\\.[A-Za-z_][A-Za-z0-9_]*") || script.length()>128)throw new IllegalArgumentException("Invalid aircraft script");
  return scripts.add(script) || scripts.contains(script);
 }
 static boolean hasProfile(BaseVehicle v){return v!=null && v.getScript()!=null && scripts.contains(v.getScript().getFullName());}
 public static boolean registered(BaseVehicle v){return AircraftRender.javaSimulation() && hasProfile(v);}
 public static boolean uncap(BaseVehicle v){
  if(!registered(v) || v.getController()==null || v.getId()<0)return false;
  try {
   // Keep stock obstruction/vegetation slowdown. Remove only the unobstructed
   // wheel-speed clamp; 100000/1 is the original method's non-limiting branch.
   float slow=slowFactor.getFloat(v);
   if(!Float.isFinite(slow) || slow>0)return false;
   Bullet.setVehicleVelocityMultiplier(v.getId(),100000f,1f);
   return true;
  }catch(Throwable e){if(failures.add(e.getClass().getName()))System.out.println("[VSC] aircraft speed bridge unavailable: "+e);return false;}
 }
}
