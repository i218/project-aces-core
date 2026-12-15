package vsc.render;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import org.joml.Vector3f;
import org.joml.Quaternionf;
import se.krka.kahlua.vm.KahluaTable;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.iso.IsoCell;
import zombie.vehicles.BaseVehicle;
/** Optional SourceMovement/Parkour support. Geometry belongs to aircraft packs. */
public final class AircraftWalkSurface {
 private record Mesh(float[] walk,float[] noStep) {}
 private record Frame(float x,float y,float height,Quaternionf q,float[] walk,float[] noStep) {}
 private static final Map<String,Mesh> meshes=new ConcurrentHashMap<>();
 private static final Map<BaseVehicle,Frame> frames=new WeakHashMap<>();
 private record Probe(BaseVehicle vehicle,float top) {}
 private static final ThreadLocal<Probe> probe=new ThreadLocal<>();
 @LuaMethod(name="VSCRegisterAircraftWalkSurface",global=true)
 public static void register(String script,KahluaTable walk,KahluaTable noStep) {
  if(script==null||!script.startsWith("Base."))throw new IllegalArgumentException("Invalid walk surface");
  float[] triangles=values(walk);if(triangles.length==0)throw new IllegalArgumentException("Missing walk triangles");
  meshes.put(script,new Mesh(triangles,values(noStep)));synchronized(frames){frames.clear();}
 }
 private static float[] values(KahluaTable t){
  int n=t==null?0:t.len();if(n%9!=0||n>180000)throw new IllegalArgumentException("Invalid triangle array");
  float[] out=new float[n];for(int i=0;i<n;i++){Object v=t.rawget(i+1);if(!(v instanceof Number a)||!Double.isFinite(a.doubleValue())||Math.abs(a.doubleValue())>30)throw new IllegalArgumentException("Invalid triangle vertex");out[i]=a.floatValue();}return out;
 }
 public static boolean owns(BaseVehicle v){return v!=null&&v.getScript()!=null&&meshes.containsKey(v.getScript().getFullName());}
 static float[] world(float x,float y,float height,Quaternionf q,float[] src){
  float[] out=new float[src.length];Vector3f p=new Vector3f();
  for(int i=0;i<src.length;i+=3){
   q.transform(p.set(src[i],src[i+1],src[i+2]));
   out[i]=x+p.x;out[i+1]=y+p.z;out[i+2]=(height+p.y)/AircraftRender.HEIGHT_SCALE;
  }
  return out;
 }
 private static synchronized Frame frame(BaseVehicle v){
  Mesh m=meshes.get(v.getScript().getFullName());Frame f=frames.get(v);
  float x=v.getX(),y=v.getY(),height=v.jniTransform.origin.y;
  Quaternionf q=v.jniTransform.getRotation(new Quaternionf());
  if(f==null||f.x!=x||f.y!=y||f.height!=height||!f.q.equals(q)){
   f=new Frame(x,y,height,q,world(x,y,height,q,m.walk),world(x,y,height,q,m.noStep));frames.put(v,f);
  }
  return f;
 }
 private static float hit(float[] tris,float x,float y){
  float top=Float.NaN;
  for(int i=0;i<tris.length;i+=9){float ax=tris[i],ay=tris[i+1],bx=tris[i+3],by=tris[i+4],cx=tris[i+6],cy=tris[i+7];float den=(by-cy)*(ax-cx)+(cx-bx)*(ay-cy);if(Math.abs(den)<1e-7)continue;
   float a=((by-cy)*(x-cx)+(cx-bx)*(y-cy))/den,b=((cy-ay)*(x-cx)+(ax-cx)*(y-cy))/den,c=1-a-b;
   if(a<-.0001||b<-.0001||c<-.0001)continue;float z=a*tris[i+2]+b*tris[i+5]+c*tris[i+8];if(Float.isNaN(top)||z>top)top=z;
  }return top;
 }
 public static float top(BaseVehicle v,float x,float y){
  if(!owns(v))return Float.NaN;
  Vector3f up=v.getUpVector(new Vector3f());if(up.y<.7f)return Float.NaN;
  Frame f=frame(v);float top=hit(f.walk,x,y),forbidden=hit(f.noStep,x,y);
  if(!Float.isNaN(forbidden)&& (Float.isNaN(top)||forbidden>=top-.08f/AircraftRender.HEIGHT_SCALE))return Float.NaN;
  return top;
 }
 public static float roof(BaseVehicle v,float original){
  if(!owns(v))return original;
  Probe p=probe.get();probe.remove();return p!=null&&p.vehicle==v?p.top:Float.NaN;
 }
 public static boolean over(BaseVehicle v,float x,float y,boolean original){
  if(!owns(v)){probe.remove();return original;}
  float z=top(v,x,y);
  if(Float.isNaN(z)){probe.remove();return false;}
  probe.set(new Probe(v,z));return true;
 }
 public static BaseVehicle under(IsoCell cell,float x,float y,double feet,double reach,float[] out,BaseVehicle original){
  BaseVehicle best=owns(original)?null:original;float maximum=best==null?Float.NEGATIVE_INFINITY:out[0];
  for(BaseVehicle v:cell.getVehicles())if(owns(v)&&Math.abs(v.getX()-x)<12&&Math.abs(v.getY()-y)<12){float z=top(v,x,y);if(!Float.isNaN(z)&&feet>=z-reach&&z>maximum){best=v;maximum=z;}}
  out[0]=best==null?-1:maximum;return best;
 }
 @LuaMethod(name="VSCIsAircraftWalkSupport",global=true)
 public static boolean above(BaseVehicle v,float x,float y,float feet){float z=top(v,x,y);return !Float.isNaN(z)&&feet>=z-.12f;}
}
