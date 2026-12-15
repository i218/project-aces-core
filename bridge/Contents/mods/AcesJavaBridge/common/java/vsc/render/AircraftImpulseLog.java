package vsc.render;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.debug.DebugType;
import zombie.vehicles.BaseVehicle;
/** One owned call, one thread, one native format; never changes logging channels or physics. */
public final class AircraftImpulseLog {
 public static final String FORMAT="applyImpulseGeneric! from(%f, %f, %f). relPos(%f, %f, %f). isActive: %s, isStatic: %s";
 private static final class Scope {
  final BaseVehicle requested;final boolean quiet;BaseVehicle actual;int depth;
  Scope(BaseVehicle v,boolean quiet){requested=v;this.quiet=quiet;}
 }
 private static final StackWalker caller=StackWalker.getInstance();
 private static final ThreadLocal<Scope> current=new ThreadLocal<>();
 private AircraftImpulseLog(){}
 @LuaMethod(name="VSCApplyAircraftImpulse",global=true)
 public static boolean apply(BaseVehicle vehicle,float x,float y,float z,float dx,float dy,float dz,float amount,boolean fullDebug){
  if(!AircraftSpeed.registered(vehicle))return false;
  Scope previous=current.get();current.set(new Scope(vehicle,!fullDebug));
  try {vehicle.applyImpulseGeneric(x,y,z,dx,dy,dz,amount);return true;}
  finally {if(previous==null)current.remove();else current.set(previous);}
 }
 public static void enter(BaseVehicle vehicle){Scope s=current.get();if(s!=null){s.depth++;if(s.depth==1)s.actual=vehicle;}}
 public static void exit(){Scope s=current.get();if(s!=null&&s.depth>0){s.depth--;if(s.depth==0)s.actual=null;}}
 public static boolean suppress(DebugType type,String format,Object[] arguments){
  Scope s=current.get();
  if(!(s!=null&&s.quiet&&s.depth==1&&s.actual==s.requested&&type==DebugType.General
   &&FORMAT.equals(format)&&arguments!=null&&arguments.length==8))return false;
  // Fail open if another patch changes the call path. Matching text from callbacks is foreign.
  return caller.walk(frames->frames.skip(2).findFirst().map(f->f.getClassName().equals("zombie.vehicles.BaseVehicle")
   &&f.getMethodName().equals("applyImpulseGeneric")).orElse(false));
 }
}
