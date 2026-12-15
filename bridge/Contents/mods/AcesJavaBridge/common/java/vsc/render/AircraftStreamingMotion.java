package vsc.render;
import java.lang.reflect.Field;
import java.util.*;
import java.lang.ref.WeakReference;
import zombie.characters.IsoGameCharacter;
import zombie.core.physics.Bullet;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.vehicles.BaseVehicle;
/** Preserve linear momentum across native chunk freezes, never bypass readiness. */
public final class AircraftStreamingMotion {
 private AircraftStreamingMotion() {}
 private record Held(int id,WeakReference<IsoGameCharacter> driver,Object authority,long at,float[] state,boolean protectDamage,
   org.joml.Vector3f origin,org.joml.Quaternionf rotation,boolean massHold) {}
 private static final Map<BaseVehicle,Held> held=Collections.synchronizedMap(new WeakHashMap<>());
 private record State(boolean active,boolean frozen,long revision) {}
 private static final Map<BaseVehicle,State> transitions=new WeakHashMap<>();
 /** Sample on capture/simulation threads; render consumes the captured revision only. */
 public static long revision(BaseVehicle v)throws Exception {
  if(v==null || AircraftRender.profile(v)==null)return 0;
  boolean active=v.isPhysicsActive(),blocked=frozen!=null && frozen.getBoolean(v);
  synchronized(transitions){State old=transitions.get(v);long value=old==null?0:old.revision;
   if(old!=null && (old.active!=active || old.frozen!=blocked))value++;
   transitions.put(v,new State(active,blocked,value));return value;}
 }
 static void discontinuity(BaseVehicle v)throws Exception {
  revision(v);synchronized(transitions){State old=transitions.get(v);if(old!=null)transitions.put(v,new State(old.active,old.frozen,old.revision+1));}
 }
 private static final Field lastCrashVelocity;
 static {Field f=null;try{f=BaseVehicle.class.getDeclaredField("lastLinearVelocity");f.setAccessible(true);}catch(Exception ignored){}lastCrashVelocity=f;}
 private static boolean clearContacts(BaseVehicle v){return v.getScript()!=null && v.getScript().getExtents().x<0 && v.getScript().getExtents().z<0;}
 /** Rebase only the native speed-difference crash detector, never repair parts. */
 private static void crashBaseline(BaseVehicle v,float x,float y,float z,boolean restored)throws Exception {
  if(lastCrashVelocity==null)return;
  ((org.joml.Vector3f)lastCrashVelocity.get(v)).set(x,y,z);v.jniIsCollide=false;
  // Bullet already accepted this resume packet; keep its JNI mirror in sync.
  if(restored)v.jniLinearVelocity.set(x,y,z);
 }
 private static final Field frozen;
 static {Field f=null;try{f=BaseVehicle.class.getDeclaredField("disableSimulationDueToLackOfSurroundingChunks");f.setAccessible(true);}catch(Exception ignored){}frozen=f;}
 private static final Field desired;
 static {Field f=null;try{f=BaseVehicle.class.getDeclaredField("desirePhysicsActive");f.setAccessible(true);}catch(Exception ignored){}desired=f;}
 private static boolean owner(BaseVehicle v){return !GameServer.server && (!GameClient.client || v.isLocalPhysicSim());}
 static boolean waitingForChunks(BaseVehicle v){
  try{return frozen!=null && frozen.getBoolean(v);}catch(IllegalAccessException ignored){return false;}
 }
 @se.krka.kahlua.integration.annotations.LuaMethod(name="VSCAircraftWaitingForChunks",global=true)
 public static boolean waiting(BaseVehicle v){return v!=null && AircraftSpeed.registered(v) && waitingForChunks(v);}
 @se.krka.kahlua.integration.annotations.LuaMethod(name="VSCAircraftCheckpointVelocity",global=true)
 public static String checkpointVelocity(BaseVehicle v){
  Held h=v==null?null:held.get(v);
  Forecast f=h==null?null:predictionVelocity(v);
  return f!=null && f.held()?h.state[7]+"|"+h.state[8]+"|"+h.state[9]:"";
 }
 private static void restoreMass(BaseVehicle v,Held h){
  if(h.massHold && v.getId()==h.id && !v.isRemovedFromWorld() && Float.isFinite(v.getMass()) && v.getMass()>0)
   Bullet.setVehicleMass(v.getId(),v.getMass());
 }
 /** update() writes this effective mass every frame, independently of
  * updateTotalMass(). Keep the streaming hold while Java getMass stays real. */
 public static float effectiveMass(BaseVehicle v,float normal){
  Held h=held.get(v);
  try{
   if(h!=null && h.massHold && frozen!=null && frozen.getBoolean(v) && owner(v)
       && AircraftSpeed.registered(v) && v.getId()==h.id && v.getDriver()==h.driver.get()
       && v.netPlayerAuthorization==h.authority)return 0;
  }catch(Exception ignored){}
  return normal;
 }
 /** Repair only an orphaned native loading transition after readiness returns.
  * An explicit stop, changed pilot/authority or still-missing chunks never wake. */
 public static void watch(BaseVehicle v)throws Exception{
  Held h=held.get(v);if(h==null || frozen==null)return;
  if(!owner(v) || !AircraftSpeed.registered(v) || v.getId()!=h.id
      || v.getDriver()!=h.driver.get() || v.netPlayerAuthorization!=h.authority){restoreMass(v,h);held.remove(v);return;}
  if(frozen.getBoolean(v))return;
  if(!v.isPhysicsActive() && !v.isStatic && desired!=null && desired.getBoolean(v))v.setPhysicsActive(true,false);
  else if(v.isPhysicsActive()){restoreMass(v,h);after(v);}
 }
 private static final StackWalker callers=StackWalker.getInstance(StackWalker.Option.RETAIN_CLASS_REFERENCE);
 /** The vanilla missing-square rescue clamps XY into the old chunk and replaces
  * altitude by 0.2. At a streaming edge this teleports an airborne body into a
  * building. Reject only that update() call, before it reaches Bullet. */
 public static boolean rejectGroundRescue(BaseVehicle v,zombie.core.physics.Transform requested) {
  if(v==null || requested==null || !AircraftSpeed.registered(v) || !owner(v)
      || Math.abs(v.getZ()-.2f)>.00001f)return false;
  var old=v.jniTransform;
  if(old==null || !old.origin.isFinite()
      || !requested.origin.isFinite() || Math.abs(requested.origin.y-.2f)>.00001f)return false;
  // In the supported B42.21 update bytecode this is its ONLY setWorldTransform
  // call: the missing-square rescue. Match that call site, not the old chunk's
  // bounds or a re-created basis. Those redundant pose comparisons can reject
  // the protection after streaming/world-origin updates and during low flight.
  if(!callers.walk(s->s.limit(6).anyMatch(f->f.getDeclaringClass()==BaseVehicle.class && f.getMethodName().equals("update"))))return false;
  float x=old.origin.x+zombie.core.physics.WorldSimulation.instance.offsetX;
  float y=old.origin.z+zombie.core.physics.WorldSimulation.instance.offsetY;
  // Undo the Java coordinates already clamped by update(). Keep the current
  // native pose, rotation, velocity, and native surrounding-chunks gate intact.
  v.setX(x);v.setY(y);v.setZ(0);
  return true;
 }
 public record Forecast(float x,float z,boolean held){}
 @se.krka.kahlua.integration.annotations.LuaMethod(name="VSCAircraftHoldTelemetry",global=true)
 public static String telemetry(BaseVehicle v){
  if(!AircraftTelemetry.isEnabled() || v==null || !AircraftSpeed.registered(v))return "";
  Held h=held.get(v);float[] current=new float[BaseVehicle.PHYSICS_PARAM_COUNT];
  String height="",speed="",distance="",error="";
  if(Bullet.getOwnVehiclePhysics(v.getId(),current)==0 && finite(current)){
   height=Float.toString(current[2]);speed=Double.toString(Math.sqrt(current[7]*current[7]+current[8]*current[8]+current[9]*current[9]));
   if(h!=null){
    distance=Double.toString(Math.sqrt(Math.pow(current[0]-h.state[0],2)+Math.pow(current[1]-h.state[1],2)+Math.pow(current[2]-h.state[2],2)));
    error=Double.toString(Math.sqrt(Math.pow(current[7]-h.state[7],2)+Math.pow(current[8]-h.state[8],2)+Math.pow(current[9]-h.state[9],2)));
   }
  }
  return (h==null?"0":"1")+"|"+(h==null?"":(System.nanoTime()-h.at)*1e-6)+"|"+(h==null?"":h.massHold?"1":"0")
      +"|"+height+"|"+speed+"|"+distance+"|"+error;
 }
 /** Keep the same bounded forecast during a native wait instead of oscillating
  * between a moving lookahead and a zero-speed window. Never changes momentum. */
 public static Forecast predictionVelocity(BaseVehicle v){
  Held h=held.get(v);
  try{
   if(h!=null && frozen!=null && frozen.getBoolean(v) && owner(v) && v.getId()==h.id
       && v.getDriver()==h.driver.get() && v.netPlayerAuthorization==h.authority){
    var p=v.jniTransform.origin;var q=v.jniTransform.getRotation(new org.joml.Quaternionf());
    float dot=q.dot(h.rotation);
    // Compare snapshots from the same JNI coordinate frame, independent of
    // the native packet's game-position layout or shifted world origin.
    if(p.distance(h.origin)<=.05f && Math.abs(dot)>=.99999f)
     return new Forecast(h.state[7],h.state[9],true);
   }
  }catch(Exception ignored){}
  return new Forecast(v.jniLinearVelocity.x,v.jniLinearVelocity.z,false);
 }
 private static boolean finite(float[] a){for(int i=0;i<10;i++)if(!Float.isFinite(a[i]))return false;return true;}
 /** Cargo/part mass can change during a loading wait; keep the native hold,
  * while Java retains the new real mass for the subsequent wake. */
 public static void massChanged(BaseVehicle v)throws Exception {
  Held h=held.get(v);
  if(h!=null && h.massHold && frozen!=null && frozen.getBoolean(v) && v.getId()==h.id && owner(v))
   Bullet.setVehicleMass(v.getId(),0);
 }
 @se.krka.kahlua.integration.annotations.LuaMethod(name="VSCResumeAircraftMomentum",global=true)
 public static String resume(BaseVehicle v,double x,double y,double z)throws Exception {
  if(v==null || !AircraftSpeed.registered(v))return "unavailable";
  if(!Double.isFinite(x+y+z) || Math.max(Math.max(Math.abs(x),Math.abs(y)),Math.abs(z))>10000)throw new IllegalArgumentException("Invalid saved momentum");
  if(!owner(v) || !v.isPhysicsActive() || v.isStatic || frozen==null || frozen.getBoolean(v))return "blocked";
  float[] current=new float[BaseVehicle.PHYSICS_PARAM_COUNT];
  if(Bullet.getOwnVehiclePhysics(v.getId(),current)!=0 || !finite(current))return "blocked";
  // JNI velocity visible to Lua can lag behind the native restore. Never add a second recovery.
  if(Math.hypot(current[7],current[9])>.5 || Math.abs(current[8])>5)return "moving";
  current[7]=(float)x;current[8]=(float)y;current[9]=(float)z;
  Bullet.setOwnVehiclePhysics(v.getId(),current,false);
  crashBaseline(v,current[7],current[8],current[9],true);
  discontinuity(v);
  return "restored";
 }
 public static boolean before(BaseVehicle v,boolean active,boolean setStatic)throws Exception {
  revision(v);
  Held previous=held.get(v);
  boolean waiting=frozen!=null && frozen.getBoolean(v);
  // Native setVehicleStatic clears velocity. Its next internal tick then treats
  // a restored flight velocity as a new acceleration and clamps it to 3.5 m/s.
  // Zero inverse mass holds the same rigid body without erasing that history.
  // Restore the real mass before any wake, manual stop or ownership transition.
  if(previous!=null && previous.massHold && (!waiting || !active || !AircraftSpeed.registered(v) || !owner(v))) {
   restoreMass(v,previous);
  }
  if(frozen==null || !AircraftSpeed.registered(v) || !owner(v)){held.remove(v);return setStatic;}
  if(!active){held.remove(v);return setStatic;}
  if(previous!=null)return previous.massHold && waiting?false:setStatic;
  if(!setStatic || !waiting || !v.isPhysicsActive() || v.isStatic)return setStatic;
  float[] state=new float[BaseVehicle.PHYSICS_PARAM_COUNT];
  if(Bullet.getOwnVehiclePhysics(v.getId(),state)!=0 || !finite(state))return setStatic;
  // Native streaming freezes also stop landing rolls. Stationary aircraft stay
  // untouched; capture moving aircraft only at this exact native freeze edge.
  if(Math.hypot(state[7],state[9])<=1 && v.jniTransform.origin.y<=AircraftRender.HEIGHT_SCALE)return setStatic;
  boolean massHold=Float.isFinite(v.getMass()) && v.getMass()>0;
  if(massHold)Bullet.setVehicleMass(v.getId(),0);
  held.put(v,new Held(v.getId(),new WeakReference<>(v.getDriver()),v.netPlayerAuthorization,System.nanoTime(),state,clearContacts(v),
    new org.joml.Vector3f(v.jniTransform.origin),v.jniTransform.getRotation(new org.joml.Quaternionf()),massHold));
  return massHold?false:setStatic;
 }
 public static void after(BaseVehicle v)throws Exception {
  revision(v);
  if(frozen==null)return;
  if(frozen.getBoolean(v)) {
   Held h=held.get(v);
   if(h!=null && owner(v) && v.getDriver()==h.driver.get() && v.netPlayerAuthorization==h.authority)
    crashBaseline(v,h.massHold?h.state[7]:0,h.massHold?h.state[8]:0,h.massHold?h.state[9]:0,false);
   return;
  }
  Held old=held.remove(v);if(old==null)return;
  if(!owner(v) || !v.isPhysicsActive() || v.isStatic || v.getId()!=old.id || v.getDriver()!=old.driver.get()
    || v.netPlayerAuthorization!=old.authority)return;
  float[] current=new float[BaseVehicle.PHYSICS_PARAM_COUNT];
  if(Bullet.getOwnVehiclePhysics(v.getId(),current)!=0 || !finite(current))return;
  // Never revive stale momentum after a teleport, rotation, replication or another controller.
  // World/JNI round trips can differ by millimetres at large map coordinates.
  for(int i=0;i<3;i++)if(Math.abs(current[i]-old.state[i])>.05f)return;
  float dot=0;for(int i=3;i<7;i++)dot+=current[i]*old.state[i];
  if(Math.abs(dot)<.99999f)return;
  if(old.massHold) {
   // Momentum never left Bullet. Do not overwrite a new collision, controller
   // or replication result with a saved packet on the way out of the hold.
   if(clearContacts(v))crashBaseline(v,current[7],current[8],current[9],true);
   return;
  }
  float horizontal=(float)Math.hypot(current[7],current[9]);
  if(horizontal>.5f || Math.abs(current[8])>5)return; // Allow small resume/gravity residuals, never overwrite established motion.
  if(!old.protectDamage && v.jniIsCollide)return; // A newly loaded real ground obstacle wins.
  // B42.21 native packet layout: xyz, quaternion, linear xyz, wheel count/data.
  // Read a fresh packet and change ONLY the three velocity fields. No old pose/wheels.
  System.arraycopy(old.state,7,current,7,3);
  Bullet.setOwnVehiclePhysics(v.getId(),current,false);
  if(clearContacts(v) || !old.protectDamage)crashBaseline(v,current[7],current[8],current[9],true);
  discontinuity(v);
 }
}
