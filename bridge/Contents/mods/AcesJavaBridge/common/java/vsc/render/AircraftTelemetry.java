package vsc.render;
import java.lang.reflect.Field;
import java.util.*;
import java.lang.ref.WeakReference;
import org.joml.Vector3f;
import org.joml.Vector4f;
import org.joml.Matrix4f;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.characters.IsoPlayer;
import zombie.core.physics.WorldSimulation;
import zombie.iso.*;
import zombie.vehicles.BaseVehicle;

/** Read-only diagnostics. No Viewpoint class dependency on dedicated servers. */
public final class AircraftTelemetry {
 private AircraftTelemetry() {}
 private static volatile boolean enabled;
 public static boolean isEnabled(){return enabled;}
 @LuaMethod(name="VSCSetAircraftTelemetryEnabled",global=true)
 public static synchronized void setEnabled(boolean value) {
  if(enabled==value)return;
  enabled=false;
  frames.clear();latest.clear();rendered.clear();scenes.clear();freezes.clear();sequence=0;
  AircraftStreaming.clearTelemetry();
  AircraftReliefMotion.clearTelemetry();
  enabled=value;
 }
 private static final Map<Object,FrameSample> frames=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<BaseVehicle,FrameSample> latest=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<Object,WeakReference<Object>> scenes=Collections.synchronizedMap(new WeakHashMap<>());
 private static final Map<BaseVehicle,FrameSample> rendered=Collections.synchronizedMap(new WeakHashMap<>());
 private static long sequence;
 private static final Map<BaseVehicle,Freeze> freezes=Collections.synchronizedMap(new WeakHashMap<>());
 private static final class Freeze {boolean frozen;long transitions,changed,total;}
 public static void streamingState(BaseVehicle v) {
  if(!enabled)return;
  if(frozen==null || !AircraftSpeed.registered(v))return;
  try {boolean state=frozen.getBoolean(v);long now=System.nanoTime();
   synchronized(freezes){
    Freeze f=freezes.get(v);
    if(f==null){f=new Freeze();f.frozen=state;f.changed=now;freezes.put(v,f);}
    else if(f.frozen!=state){if(f.frozen)f.total+=now-f.changed;f.changed=now;f.frozen=state;f.transitions++;}
   }
  }catch(Exception ignored){}
 }
 private record FrameSample(WeakReference<BaseVehicle> owner,long sequence,long captured,long aligned,long placed,
   int third,Vector3f centre,Vector3f eye,float pivotError,Projection projection) {}
 private record Projection(long at,long frame,float x,float y,float z,float w,int inside) {}
 private static final Field frozen;
 static {Field f=null;try{f=BaseVehicle.class.getDeclaredField("disableSimulationDueToLackOfSurroundingChunks");f.setAccessible(true);}catch(Exception ignored){}frozen=f;}
 public static void begin(Object frame,BaseVehicle v) {
  if(!enabled)return;
  if(v==null){frames.remove(frame);scenes.remove(AircraftRender.get(frame,"scene"));return;}
  long seq; synchronized(AircraftTelemetry.class){seq=++sequence;}
  FrameSample s=new FrameSample(new WeakReference<>(v),seq,System.nanoTime(),0,0,-1,null,null,Float.NaN,null);
  frames.put(frame,s);latest.put(v,s);scenes.put(AircraftRender.get(frame,"scene"),new WeakReference<>(frame));
 }
 public static void align(Object frame,BaseVehicle v,Vector3f centre) {
  if(!enabled)return;
  FrameSample old=frames.get(frame);if(old==null || old.owner.get()!=v)return;
  Object shot=AircraftRender.get(frame,"cameraShot");
  Vector3f pivot=new Vector3f(AircraftRender.number(shot,"pivotX"),AircraftRender.number(shot,"pivotY"),AircraftRender.number(shot,"pivotZ"));
  FrameSample s=new FrameSample(old.owner,old.sequence,old.captured,System.nanoTime(),0,
   (Boolean)AircraftRender.get(shot,"on")?1:0,new Vector3f(centre),null,pivot.distance(centre),null);
  frames.put(frame,s);latest.put(v,s);
 }
 public static void placed(Object frame,float[] eye) {
  if(!enabled)return;
  FrameSample old=frames.get(frame);if(old==null || old.owner.get()==null)return;
  Object shot=AircraftRender.get(frame,"cameraShot");
  Vector3f pivot=new Vector3f(AircraftRender.number(shot,"pivotX"),AircraftRender.number(shot,"pivotY"),AircraftRender.number(shot,"pivotZ"));
  FrameSample s=new FrameSample(old.owner,old.sequence,old.captured,old.aligned,System.nanoTime(),old.third,
   old.centre,new Vector3f(eye[0],eye[1],eye[2]),old.centre==null?Float.NaN:pivot.distance(old.centre),null);
  frames.put(frame,s);latest.put(old.owner.get(),s);
 }
 // Actual SceneDrawer input to WorldRenderer, after placement/direction/free-camera stages.
 // This is separate from walking/hand eye calls, which may overwrite the earlier placement sample.
 public static void rendered(Object scene,Matrix4f view,float x,float y,float z) {
  if(!enabled)return;
  var ref=scenes.get(scene);Object frame=ref==null?null:ref.get();
  FrameSample old=frame==null?null:frames.get(frame);BaseVehicle owner=old==null?null:old.owner.get();
  if(owner==null || AircraftRender.freeCamera(frame))return;
  long at=System.nanoTime();Vector4f clip=null;
  if(old.centre!=null)clip=new Matrix4f((Matrix4f)AircraftRender.get(scene,"projection")).mul(view).transform(new Vector4f(old.centre,1));
  boolean finite=clip!=null && Float.isFinite(clip.x+clip.y+clip.z+clip.w) && Math.abs(clip.w)>1e-8f;
  float nx=finite?clip.x/clip.w:Float.NaN,ny=finite?clip.y/clip.w:Float.NaN,nz=finite?clip.z/clip.w:Float.NaN;
  int inside=clip==null?-1:finite && clip.w>0 && Math.abs(nx)<=1 && Math.abs(ny)<=1 && Math.abs(nz)<=1?1:0;
  long number=((Number)AircraftRender.get(frame,"number")).longValue();
  Projection projection=new Projection(at,number,nx,ny,nz,clip==null?Float.NaN:clip.w,inside);
  Object shot=AircraftRender.get(frame,"cameraShot");
  FrameSample sample=new FrameSample(old.owner,old.sequence,old.captured,old.aligned,at,
   (Boolean)AircraftRender.get(shot,"on")?1:0,old.centre,new Vector3f(x,y,z),old.pivotError,projection);
  rendered.put(owner,sample);
 }
 private static String value(float f){return Float.isFinite(f)?Float.toString(f):"";}
 private static String age(long now,long at){return at==0?"":value((now-at)*1e-6f);}
 @LuaMethod(name="VSCAircraftCameraTelemetry",global=true)
 public static String camera(BaseVehicle v) {
  if(!enabled)return "";
  FrameSample s=rendered.get(v);if(s==null)s=latest.get(v);if(s==null)return "";
  long now=System.nanoTime();Vector3f c=s.centre,e=s.eye;Projection p=s.projection;
  return String.join("|",Long.toString(s.sequence),age(now,s.captured),age(now,s.aligned),age(now,s.placed),Integer.toString(s.third),
   c==null?"":value(c.x),c==null?"":value(c.y),c==null?"":value(c.z),
   e==null?"":value(e.x),e==null?"":value(e.y),e==null?"":value(e.z),value(s.pivotError),c==null||e==null?"":value(e.distance(c)),
   p==null?"":age(now,p.at),p==null?"":value(p.x),p==null?"":value(p.y),p==null?"":value(p.z),p==null?"":value(p.w),
   p==null || p.inside<0?"":Integer.toString(p.inside),p==null?"":Long.toString(p.frame));
 }
 @LuaMethod(name="VSCAircraftStreamingTelemetry",global=true)
 public static String streaming(BaseVehicle v) {
  if(!enabled)return "";
  if(!AircraftSpeed.registered(v))return "";
  String[] out=new String[14];Arrays.fill(out,"");
  try{out[0]=frozen==null?"":(frozen.getBoolean(v)?"1":"0");out[1]=v.isPhysicsActive()?"1":"0";out[2]=v.isLocalPhysicSim()?"1":"0";
   out[3]=v.netPlayerAuthorization==null?"":v.netPlayerAuthorization.name();}catch(Exception ignored){}
  try {
   IsoCell cell=IsoWorld.instance.currentCell;
   int x=((int)Math.floor(v.jniTransform.origin.x+WorldSimulation.instance.offsetX))/8;
   int y=((int)Math.floor(v.jniTransform.origin.z+WorldSimulation.instance.offsetY))/8;
   int required=0,loaded=0;
   for(int dy=-1;dy<=1;dy++)for(int dx=-1;dx<=1;dx++){
    int bit=1<<((dy+1)*3+dx+1);
    if(IsoWorld.instance.getMetaGrid().isValidChunk(x+dx,y+dy))required|=bit;
    IsoChunk c=cell.getChunk(x+dx,y+dy);if(c!=null && c.loaded)loaded|=bit;
   }
   out[4]=Integer.toString(required);out[5]=Integer.toString(loaded);
   IsoPlayer player=v.getDriver() instanceof IsoPlayer p?p:null;
   if(player!=null){IsoChunkMap m=cell.getChunkMap(player.getPlayerNum());if(m!=null){out[6]=Integer.toString(m.worldX);out[7]=Integer.toString(m.worldY);}}
   out[8]=Integer.toString(IsoChunkMap.chunkGridWidth);
  }catch(Exception ignored){}
  try{out[9]=v.isInvalidChunkAhead()?"1":"0";out[10]=v.isInvalidChunkBehind()?"1":"0";}catch(Exception ignored){}
  streamingState(v);
  synchronized(freezes){Freeze f=freezes.get(v);if(f!=null){long now=System.nanoTime();out[11]=Long.toString(f.transitions);out[12]=value((f.total+(f.frozen?now-f.changed:0))*1e-6f);out[13]=age(now,f.changed);}}
  return String.join("|",out);
 }
}
