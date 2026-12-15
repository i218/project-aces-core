package vsc.render;
import java.util.*;
import zombie.iso.*;
import zombie.vehicles.BaseVehicle;
import zombie.core.textures.ColorInfo;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import zombie.core.opengl.RenderSettings;
/** Presentation-only outdoor sampling. Never borrows a gameplay square, Z or facing. */
public final class AircraftLighting {
 private AircraftLighting() {}
 public interface Source {
  int top(int x,int y); // Integer.MIN_VALUE means unloaded; must not request loading.
  ColorInfo outdoor(int x,int y,int z,int player);
  default boolean covered(int x,int y,int z){return false;}
  default ColorInfo sky(int player){return null;}

 }
 private static final Map<BaseVehicle,State[]> states=new WeakHashMap<>();
 private static final Map<ModelSlotRenderData,Boolean> snapshots=new WeakHashMap<>();
 private static final int[][] offsets={{0,0},{-2,0},{2,0},{0,-2},{0,2}};
 private static final class State {
  long sample,last;int x,y,z,ceiling;boolean chosen,checked,initialized,covered,openSky;float r,g,b;
  ColorInfo target;
 }
 private static boolean valid(ColorInfo c){return c!=null && Float.isFinite(c.r+c.g+c.b);}
 private static Source source() {
  IsoCell cell=IsoWorld.instance==null?null:IsoWorld.instance.getCell();
  if(cell==null)return null;
  return new Source(){
   public int top(int x,int y){IsoChunk c=cell.getChunkForGridSquare(x,y,0);return c==null?Integer.MIN_VALUE:c.getMaxLevel();}
   public ColorInfo outdoor(int x,int y,int z,int pn){IsoGridSquare s=cell.getGridSquare(x,y,z);return s!=null && s.isOutside() && !s.haveRoof?s.getLightInfo(pn):null;}
   public boolean covered(int x,int y,int z){IsoGridSquare s=cell.getGridSquare(x,y,z);return s!=null && (!s.isOutside() || s.haveRoof);}
   public ColorInfo sky(int pn){float value=RenderSettings.getInstance().getAmbientForPlayer(pn);return Float.isFinite(value)?new ColorInfo(value,value,value,1):null;}
  };
 }
 public static ColorInfo choose(BaseVehicle v,ColorInfo fallback,int player) {
  if(!AircraftRender.elevated(v) || AircraftRender.altitude(v)<0 || player<0 || player>=4)return fallback;
  if(zombie.debug.DebugOptions.instance.fboRenderChunk.nolighting.getValue())return fallback;
  return choose(v,fallback,player,System.nanoTime()/1000000,source());
 }
 public static BaseVehicle vehicle(ModelSlotRenderData data) {
  if(data==null || data.renderToTexture)return null;
  if(data.object instanceof BaseVehicle v)return AircraftRender.profile(v)==null?null:v;
  return data.inVehicle && data.character!=null?AircraftRender.aircraft(data.character):null;
 }
 public static synchronized void slot(ModelSlotRenderData data) {
  snapshots.remove(data);BaseVehicle v=vehicle(data);
  if(v==null || !AircraftRender.elevated(v) || AircraftRender.altitude(v)<0)return;
  slot(data,System.nanoTime()/1000000,source());
 }
 public static synchronized void slot(ModelSlotRenderData data,long now,Source source) {
  snapshots.remove(data);
  BaseVehicle v=vehicle(data);if(v==null || !AircraftRender.elevated(v) || AircraftRender.altitude(v)<0 || source==null)return;
  if(zombie.debug.DebugOptions.instance.fboRenderChunk.nolighting.getValue())return;
  int pn=(int)AircraftRender.number(data,"playerIndex");
  ColorInfo selected=choose(v,new ColorInfo(data.ambientR,data.ambientG,data.ambientB,1),pn,now,source);
  State[] all=states.get(v);State state=pn>=0 && pn<4 && all!=null?all[pn]:null;
  if(valid(selected) && state!=null && !state.covered && state.target!=null){
   data.ambientR=selected.r;data.ambientG=selected.g;data.ambientB=selected.b;
   snapshots.put(data,state.openSky);
  }
 }
 public static synchronized boolean adapted(ModelSlotRenderData data) {return snapshots.containsKey(data);}
 public static synchronized boolean openSky(ModelSlotRenderData data) {return Boolean.TRUE.equals(snapshots.get(data));}
 public static synchronized ColorInfo choose(BaseVehicle v,ColorInfo fallback,int player,long now,Source source) {
  if(!AircraftRender.elevated(v) || player<0 || player>=4 || source==null)return fallback;
  int x=(int)Math.floor(v.getX()),y=(int)Math.floor(v.getY());
  int ceiling=(int)Math.floor(AircraftRender.altitude(v));
  if(ceiling<0)return fallback;
  State[] all=states.computeIfAbsent(v,k->new State[4]);State s=all[player];
  if(s==null || now<s.last || now-s.last>1000){s=new State();all[player]=s;}
  if(!s.checked || now-s.sample>=250 || ceiling!=s.ceiling || Math.abs(x-s.x)>4 || Math.abs(y-s.y)>4){
   s.ceiling=ceiling;s.covered=source.covered(x,y,ceiling);
   int localTop=source.top(x,y);s.openSky=localTop!=Integer.MIN_VALUE && ceiling>localTop;
   if(s.covered){s.target=null;s.initialized=false;s.chosen=false;s.checked=true;s.sample=now;s.last=now;s.x=x;s.y=y;return fallback;}
   ColorInfo best=null;int bx=x,by=y,bz=0;float score=-Float.MAX_VALUE;
   // Retain an outdoor source within four tiles unless another is meaningfully brighter.
   if(s.chosen && s.z<=ceiling && Math.abs(x-s.x)<=4 && Math.abs(y-s.y)<=4 && source.top(s.x,s.y)>=s.z){
    ColorInfo kept=source.outdoor(s.x,s.y,s.z,player);
    if(valid(kept)){best=kept;bx=s.x;by=s.y;bz=s.z;score=(kept.r+kept.g+kept.b)/3+.08f-.02f*((x-s.x)*(x-s.x)+(y-s.y)*(y-s.y));}
   }
   for(int[] offset:offsets){
    int px=x+offset[0],py=y+offset[1],top=source.top(px,py);
    if(top==Integer.MIN_VALUE)continue;
    top=Math.min(top,ceiling);
    // At most 8 upper levels plus ground, five columns: bounded even for tall maps.
    for(int i=0;i<=8;i++){
     int z=i==8?0:top-i;if(z<0)continue;
     ColorInfo candidate=source.outdoor(px,py,z,player);
     if(valid(candidate)){
      float value=(candidate.r+candidate.g+candidate.b)/3-.02f*(offset[0]*offset[0]+offset[1]*offset[1]);
      if(value>score){best=candidate;bx=px;by=py;bz=z;score=value;}
      break;
     }
    }
   }
   s.checked=true;s.sample=now;s.chosen=best!=null;s.x=bx;s.y=by;s.z=bz;
   // Use the game's per-player ambient when the presentation neighbourhood is missing.
   // This follows night/weather/vision settings rather than adding a fixed daylight floor.
   boolean skyView=s.openSky&&AircraftIsoView.active();
   ColorInfo sky=best==null||skyView?source.sky(player):null;
   s.target=skyView&&valid(sky)?new ColorInfo(sky.r,sky.g,sky.b,1):valid(best)?new ColorInfo(best.r,best.g,best.b,1):valid(sky)?new ColorInfo(sky.r,sky.g,sky.b,1):null;
   if(s.target==null){s.initialized=false;s.last=now;return fallback;}
  }
  if(s.target==null){s.initialized=false;s.last=now;return fallback;}
  if(!s.initialized){s.r=s.target.r;s.g=s.target.g;s.b=s.target.b;s.initialized=true;}
  float blend=(float)(1-Math.exp(-Math.max(0,now-s.last)/250.0));
  s.r+=(s.target.r-s.r)*blend;s.g+=(s.target.g-s.g)*blend;s.b+=(s.target.b-s.b)*blend;s.last=now;
  return new ColorInfo(s.r,s.g,s.b,fallback==null?1:fallback.a);
 }
}
