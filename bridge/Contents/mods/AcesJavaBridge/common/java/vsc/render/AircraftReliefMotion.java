package vsc.render;

import java.lang.reflect.Method;
import java.util.Map;
import java.util.WeakHashMap;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.core.physics.Bullet;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.vehicles.BaseVehicle;

/** Aircraft-local moving terrain datum. No edits to chunks or other vehicles. */
public final class AircraftReliefMotion {
 private AircraftReliefMotion() {}
 private record Sample(Object grid,float scale,double height) {}
 private record Last(Object grid,float scale,double x,double y,double height,long at) {}
 private static final Map<BaseVehicle,Last> last=new WeakHashMap<>();
 private record Diagnostic(long at,double requested,double applied,double clamp,String reason) {}
 private static final Map<BaseVehicle,Diagnostic> diagnostics=new WeakHashMap<>();
 private static void observe(BaseVehicle v,double requested,double applied,double clamp,String reason) {
  if(AircraftTelemetry.isEnabled())diagnostics.put(v,new Diagnostic(System.nanoTime(),requested,applied,clamp,reason));
 }
 public static void clearTelemetry(){diagnostics.clear();}
 private static Method current,grid,levels,metres;
 private static Sample sample(double x,double y)throws Exception {
  if(!AircraftRender.viewpointEnabled())return null;
  if(current==null)current=Class.forName("viewpoint.far.Relief").getMethod("current");
  Object lift=current.invoke(null);if(lift==null)return null;
  if(grid==null){grid=lift.getClass().getMethod("grid");levels=lift.getClass().getMethod("levels");}
  float scale=((Number)levels.invoke(lift)).floatValue()*AircraftRender.HEIGHT_SCALE;
  if(!Float.isFinite(scale)||scale<=0)return null;
  Object field=grid.invoke(lift);if(field==null)return null;
  if(metres==null)metres=field.getClass().getMethod("metresAt",double.class,double.class);
  double height=((Number)metres.invoke(field,x,y)).doubleValue()*scale;
  return Double.isFinite(height)?new Sample(field,scale,height):null;
 }
 /** Position changes with terrain datum, never velocity, attitude or angular state. */
 public static float adjustedHeight(float height,double previousTerrain,double terrain) {
  if(!Float.isFinite(height)||!Double.isFinite(previousTerrain)||!Double.isFinite(terrain))return height;
  // A rising surface is solid: never place the hull below the native ground plane.
  return (float)Math.max(0,height+previousTerrain-terrain);
 }
 public static float rebase(float[] state,double previousTerrain,double terrain) {
  if(state==null || state.length<10)return 0;
  for(float value:state)if(!Float.isFinite(value))return 0;
  // getOwnVehiclePhysics uses game X/Y/height for POSITION; its velocities
  // remain Bullet east/up/south. Never reinterpret the two layouts alike.
  float height=adjustedHeight(state[2],previousTerrain,terrain),delta=height-state[2];
  state[2]=height;return delta;
 }
 public static boolean continuous(double x,double y,long at,double oldX,double oldY,long oldAt,double speed) {
  return at>=oldAt && at-oldAt<=1000 && Math.hypot(x-oldX,y-oldY)<=Math.max(5,speed*(at-oldAt)/1000*4);
 }
 /** The installed setter returns 2 even when the write succeeded. Confirm the
  * resulting packet instead of interpreting its opaque return as an errno. */
 public static boolean writeRebase(int id,float[] state) {
  Bullet.setOwnVehiclePhysics(id,state,false);
  float[] applied=new float[BaseVehicle.PHYSICS_PARAM_COUNT];
  if(Bullet.getOwnVehiclePhysics(id,applied)!=0)return false;
  for(int i=0;i<10;i++)if(!Float.isFinite(applied[i]) || Math.abs(applied[i]-state[i])>(i==2?.001f:.05f))return false;
  return true;
 }
 @LuaMethod(name="VSCSyncAircraftRelief",global=true)
 public static double sync(BaseVehicle v,double dt) {
  if(v==null)return 0;
  if(GameServer.server || !AircraftSpeed.registered(v) || v.getDriver()==null
      || GameClient.client&&!v.isLocalPhysicSim() || !v.isPhysicsActive() || v.isStatic
      || !Double.isFinite(dt)||dt<=0||dt>.1){last.remove(v);observe(v,0,0,0,"inactive");return 0;}
  try {
   Sample s=sample(v.getX(),v.getY());if(s==null){last.remove(v);observe(v,0,0,0,"absent");return 0;}
   long now=System.nanoTime()/1000000;
   Last before=last.put(v,new Last(s.grid,s.scale,v.getX(),v.getY(),s.height,now));
   if(before==null || before.grid!=s.grid || before.scale!=s.scale
       || !continuous(v.getX(),v.getY(),now,before.x,before.y,before.at,v.jniLinearVelocity.length())){observe(v,0,0,0,"baseline");return 0;}
   if(Math.abs(s.height-before.height)<.0001){observe(v,0,0,0,"unchanged");return 0;}
   float[] state=new float[BaseVehicle.PHYSICS_PARAM_COUNT];
   if(Bullet.getOwnVehiclePhysics(v.getId(),state)!=0){observe(v,before.height-s.height,0,0,"no-packet");return 0;}
   for(float value:state)if(!Float.isFinite(value))return 0;
   // Fail closed if another build exposes a different position layout.
   if(Math.abs(state[2]-v.jniTransform.origin.y)>.1){observe(v,before.height-s.height,0,0,"packet-mismatch");return 0;}
   float delta=rebase(state,before.height,s.height),height=state[2];
   if(Math.abs(delta)<.0001)return 0;
   // The sample was consumed before this native mutation: exceptions never replay it.
   if(!writeRebase(v.getId(),state)){observe(v,before.height-s.height,0,0,"write-unconfirmed");return 0;}
   v.jniTransform.origin.y=height;v.polyDirty=true;
   observe(v,before.height-s.height,delta,delta-(before.height-s.height),"rebased");
   return delta;
  }catch(ClassNotFoundException absent){last.remove(v);return 0;}
  catch(Throwable error){last.remove(v);AircraftRender.failure("aircraft relief datum",error);return 0;}
 }
 /** Read only. Heights use the same scaled terrain datum as sync/offset. */
 @LuaMethod(name="VSCAircraftReliefTelemetry",global=true)
 public static String telemetry(BaseVehicle v) {
  if(!AircraftTelemetry.isEnabled() || v==null || !AircraftSpeed.registered(v))return "";
  String[] out=new String[11];java.util.Arrays.fill(out,"");out[0]="0";out[10]="absent";
  try {
   Sample centre=sample(v.getX(),v.getY());
   if(centre!=null){
    out[0]="1";out[1]=Double.toString(centre.height);out[2]=Float.toString(v.jniTransform.origin.y);
    out[3]=Double.toString(v.jniTransform.origin.y+centre.height);
    Sample x0=sample(v.getX()-1,v.getY()),x1=sample(v.getX()+1,v.getY());
    Sample z0=sample(v.getX(),v.getY()-1),z1=sample(v.getX(),v.getY()+1);
    if(x0!=null && x1!=null && x0.grid==centre.grid && x1.grid==centre.grid)out[4]=Double.toString((x1.height-x0.height)/2);
    if(z0!=null && z1!=null && z0.grid==centre.grid && z1.grid==centre.grid)out[5]=Double.toString((z1.height-z0.height)/2);
    out[10]="no-sync";
   }
   Diagnostic d=diagnostics.get(v);
   if(d!=null){out[6]=Double.toString(d.requested);out[7]=Double.toString(d.applied);out[8]=Double.toString(d.clamp);
    out[9]=Double.toString((System.nanoTime()-d.at)*1e-6);out[10]=d.reason;}
  }catch(Throwable error){out[10]="unavailable";}
  return String.join("|",out);
 }
 @LuaMethod(name="VSCAircraftReliefOffset",global=true)
 public static Double offset(BaseVehicle v,double x,double y) {
  if(v==null || !AircraftSpeed.registered(v))return null;
  try {
   Sample centre=sample(v.getX(),v.getY()),point=sample(x,y);
   if(centre==null||point==null||centre.grid!=point.grid||centre.scale!=point.scale)return null;
   return point.height-centre.height;
  }catch(ClassNotFoundException absent){return null;}
  catch(Throwable error){AircraftRender.failure("aircraft relief support",error);return null;}
 }
}
