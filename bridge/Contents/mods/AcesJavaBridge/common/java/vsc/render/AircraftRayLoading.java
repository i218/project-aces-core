package vsc.render;
import java.util.*;
import java.lang.ref.WeakReference;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.characters.IsoPlayer;
import zombie.iso.*;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.vehicles.BaseVehicle;
/** Main-thread native chunk leases. Cold chunks become active only through vanilla. */
public final class AircraftRayLoading {
 private AircraftRayLoading(){}
 private static volatile boolean enabled;private static IsoCell cell;private static Object connection;
 private static final State[] states=new State[4];
 private static final Set<IsoChunk> cold=Collections.newSetFromMap(new IdentityHashMap<>());
 private static final Map<IsoChunk,Integer> owned=new IdentityHashMap<>();
 private static long next;private static int cursor;private static boolean failed;
 private static final class State {
  final WeakReference<IsoPlayer> player;final WeakReference<BaseVehicle> vehicle;final IsoChunkMap owner;
  final RayLoadingPlan plan=new RayLoadingPlan();final Map<Long,IsoChunk> leases=new LinkedHashMap<>();
  long waitingSince;boolean nativeOnly;
  State(IsoPlayer p,BaseVehicle v){player=new WeakReference<>(p);vehicle=new WeakReference<>(v);owner=new IsoChunkMap(cell);owner.ignore=true;owner.playerId=p.getPlayerNum();}
 }
 @LuaMethod(name="VSCSetAircraftRayLoading",global=true)
 public static void setEnabled(boolean value){IsoChunkMap.bSettingChunk.lock();try{enabled=value&&AircraftRender.javaSimulation();if(!enabled)clear();}finally{IsoChunkMap.bSettingChunk.unlock();}}
 @LuaMethod(name="VSCClearAircraftRayLoading",global=true)
 public static void clear(){
  IsoChunkMap.bSettingChunk.lock();try{for(int i=0;i<states.length;i++)drop(i);cold.clear();owned.clear();cell=null;connection=null;next=0;}
  finally{IsoChunkMap.bSettingChunk.unlock();}
 }
 private static int nativeKey(int x,int y){return (x<<16)+y;}
 private static boolean live(IsoPlayer p,BaseVehicle v){return p!=null&&!p.isDead()&&v!=null&&!v.isRemovedFromWorld()&&p.getVehicle()==v&&v.getDriver()==p&&AircraftSpeed.registered(v);}
 private static void release(State s,long key,IsoChunk c){
  s.leases.remove(key);c.refs.remove(s.owner);
  Integer count=owned.get(c);if(count!=null){if(count<=1)owned.remove(c);else owned.put(c,count-1);}
  if(!c.refs.isEmpty())return;
  IsoChunkMap.SharedChunks.remove(nativeKey(c.wx,c.wy),c);
  if(c.loaded){cold.remove(c);c.removeFromWorld();ChunkSaveWorker.instance.Add(c);}
  else if(cold.remove(c))WorldReuserThread.instance.addReuseChunk(c);
  // In-flight requests finish through the native load/reuse queue with no refs.
 }
 private static void drop(int index){State s=states[index];if(s==null)return;states[index]=null;for(var e:new ArrayList<>(s.leases.entrySet()))release(s,e.getKey(),e.getValue());}
 public static boolean syntheticOnly(IsoChunkMap map,IsoChunk chunk){
  if(chunk==null)return false;
  IsoChunkMap.bSettingChunk.lock();
  try{return owned.containsKey(chunk) && !chunk.refs.contains(map);}
  finally{IsoChunkMap.bSettingChunk.unlock();}
 }
 private static void acquire(State s,long key){
  int x=RayLoadingPlan.x(key),y=RayLoadingPlan.y(key);
  if(!IsoWorld.instance.getMetaGrid().isValidChunk(x,y))return;
  IsoChunk c=IsoChunkMap.SharedChunks.get(nativeKey(x,y));
  if(c==null)c=s.owner.LoadChunkForLater(x,y,0,0);
  else if(!c.refs.contains(s.owner))c.refs.add(s.owner);
  if(c!=null){s.leases.put(key,c);owned.merge(c,1,Integer::sum);}
 }
 public static void update(){
  if(!enabled||GameServer.server)return;
  try{updateInner();}catch(Throwable error){enabled=false;try{clear();}catch(Throwable cleanup){error.addSuppressed(cleanup);}
   if(!failed){failed=true;AircraftRender.failure("ray prefetch disabled",error);}}
 }
 private static void updateInner(){
  IsoCell current=IsoWorld.instance==null?null:IsoWorld.instance.currentCell;
  Object network=GameClient.client?GameClient.connection:null;
  if(current!=cell||connection!=network){clear();cell=current;connection=network;}
  if(current==null||GameClient.client&&network==null){clear();return;}
  IsoChunkMap.bSettingChunk.lock();try{
   int active=0;
   for(int i=0;i<states.length;i++){
    IsoPlayer p=i<IsoPlayer.numPlayers?IsoPlayer.players[i]:null;BaseVehicle v=p==null?null:p.getVehicle();State s=states[i];
    if(s!=null&&(!live(p,v)||s.player.get()!=p||s.vehicle.get()!=v)){drop(i);s=null;}
    if(live(p,v)){if(s==null)states[i]=new State(p,v);active++;}
   }
   if(active==0){next=0;return;}
   long now=System.nanoTime();if(now<next)return;next=now+100_000_000L;
   if(!GameClient.client)for(State s:states)if(s!=null && !s.nativeOnly){
    BaseVehicle v=s.vehicle.get();
    if(v==null || !AircraftStreamingMotion.waitingForChunks(v)){s.waitingSince=0;continue;}
    if(s.waitingSince==0)s.waitingSince=now;
    if(now-s.waitingSince>2_000_000_000L){
     // Leave genuinely requested chunks to the native player map. A stalled
     // speculative cone must not compete with recovery for the rest of this flight.
     s.nativeOnly=true;
     for(var e:new ArrayList<>(s.leases.entrySet()))release(s,e.getKey(),e.getValue());
     System.out.println("[VSC] solo streaming hold: released speculative aircraft chunks; native loading remains active");
    }
   }
   // A saturated native activation queue must not evict unrelated completions.
   int handoffs=2;
   // If native physics is waiting, activate its own cold neighbours first.
   // This uses the same world coordinates as BaseVehicle.hasChunksAllAround.
   if(!GameClient.client)for(State s:states)if(s!=null && handoffs>0){
    BaseVehicle v=s.vehicle.get();IsoPlayer player=s.player.get();
    if(v==null || player==null || !AircraftStreamingMotion.waitingForChunks(v))continue;
    IsoChunkMap map=cell.getChunkMap(player.getPlayerNum());
    if(map==null || map.ignore)continue;
    var origin=v.jniTransform.origin;
    var simulation=zombie.core.physics.WorldSimulation.instance;
    int x=Math.floorDiv((int)Math.floor(origin.x+simulation.offsetX),8);
    int y=Math.floorDiv((int)Math.floor(origin.z+simulation.offsetY),8);
    for(int dy=-1;dy<=1 && handoffs>0;dy++)for(int dx=-1;dx<=1 && handoffs>0;dx++){
     int wx=x+dx,wy=y+dy,width=IsoChunkMap.chunkGridWidth;
     int lx=wx-map.worldX+width/2,ly=wy-map.worldY+width/2;
     if(lx<0 || ly<0 || lx>=width || ly>=width || !IsoWorld.instance.getMetaGrid().isValidChunk(wx,wy))continue;
     int key=nativeKey(wx,wy);
     IsoChunk chunk=IsoChunkMap.SharedChunks.get(key),mapped=map.getChunk(lx,ly);
     if(s.nativeOnly && !readyAt(mapped,wx,wy)){
      // A reused chunk can leave a non-null slot and an obsolete key. Repair
      // the lookup by identity without touching the chunk at its new coordinates.
      if(chunk!=null && (chunk.wx!=wx || chunk.wy!=wy)){
       IsoChunkMap.SharedChunks.remove(key,chunk);chunk=null;
      }
      if(chunk==null){map.LoadChunkForLater(wx,wy,lx,ly);handoffs--;continue;}
      if(!chunk.refs.contains(map))map.LoadChunkForLater(wx,wy,lx,ly);
      if(chunk.loaded && chunk.refs.contains(map) && map.setChunkDirect(chunk,false)){handoffs--;continue;}
     }
     if(chunk!=null && cold.contains(chunk) && chunk.refs.contains(map) && queueActivation(chunk))handoffs--;
    }
   }
   for(IsoChunk c:new ArrayList<>(cold)){
    if(handoffs==0)break;
    for(IsoChunkMap m:cell.chunkMap)if(m!=null&&!m.ignore&&c.refs.contains(m)
     &&Math.abs(c.wx-m.worldX)<=IsoChunkMap.chunkGridWidth/2&&Math.abs(c.wy-m.worldY)<=IsoChunkMap.chunkGridWidth/2){
     if(queueActivation(c))handoffs--;break;
    }
   }
   int cap=Math.min(RayLoadingPlan.MAX,192/active);
   for(State s:states)if(s!=null && !s.nativeOnly){
    var v=s.vehicle.get();var velocity=AircraftStreamingMotion.predictionVelocity(v);
    Set<Long> wanted=s.plan.update(v.getX(),v.getY(),velocity.x(),velocity.z(),cap);
    for(var e:new ArrayList<>(s.leases.entrySet()))if(!wanted.contains(e.getKey()))release(s,e.getKey(),e.getValue());
   }
   int budget=4,pending=0;
   for(IsoChunk c:owned.keySet())if(!c.loaded&&!cold.contains(c))pending++;
   for(int n=0;n<states.length;n++){
    State s=states[(cursor+n)%states.length];if(s==null || s.nativeOnly)continue;
    for(long key:s.plan.keys())if(!s.leases.containsKey(key)){
     boolean exists=IsoChunkMap.SharedChunks.containsKey(nativeKey(RayLoadingPlan.x(key),RayLoadingPlan.y(key)));
     if(!exists&&(budget<=0||pending>=16))continue;
     acquire(s,key);if(!exists&&s.leases.containsKey(key)){budget--;pending++;}
    }
   }
   cursor=(cursor+1)%states.length;
  }finally{IsoChunkMap.bSettingChunk.unlock();}
 }
 static boolean readyAt(IsoChunk chunk,int x,int y){return chunk!=null && chunk.wx==x && chunk.wy==y && chunk.loaded;}
 /** The native worker clears squares and refs even after detecting a live
  * reference. Detach empty mappings before reuse and leave active owners intact. */
 public static boolean preventReuse(IsoChunk chunk){
  if(chunk==null)return false;
  IsoChunkMap.bSettingChunk.lock();try{
   int key=nativeKey(chunk.wx,chunk.wy);
   if(skipRecycled(chunk)){
    // A native load completion can be refused while a player map moves.
    // Retain the completed data for the next eligible activation.
    if(!chunk.loaded && cell!=null && IsoChunkMap.SharedChunks.get(key)==chunk)
     for(IsoChunkMap map:cell.chunkMap)if(map!=null && !map.ignore && chunk.refs.contains(map)){cold.add(chunk);break;}
    return true;
   }
   cold.remove(chunk);
   IsoChunkMap.SharedChunks.remove(key,chunk);
   return false;
  }finally{IsoChunkMap.bSettingChunk.unlock();}
 }
 public static boolean skipRecycled(IsoChunk chunk){
  // The queue producer already detached the mapping. Do not take the map
  // lock on the worker: shutdown can wait for this worker to exit.
  return chunk!=null && (!chunk.refs.isEmpty() || IsoChunkMap.chunkStore.contains(chunk));
 }
 /** Only intercept native recycling of our own completed, non-active chunks. */
 public static boolean retain(IsoChunk chunk){
  IsoChunkMap.bSettingChunk.lock();try{
   if(!enabled||!owned.containsKey(chunk))return false;
   if(!chunk.loaded)cold.add(chunk);return true;
  }finally{IsoChunkMap.bSettingChunk.unlock();}
 }
 static boolean takeCold(IsoChunk chunk){return cold.remove(chunk);}
 static void returnCold(IsoChunk chunk){
  if(owned.containsKey(chunk))cold.add(chunk);
  else if(!IsoChunk.loadGridSquare.contains(chunk)&&IsoChunk.loadGridSquare.size()<32)IsoChunk.loadGridSquare.add(chunk);
 }
 /** Re-submit cold data when a real player's window asks for it; no fake loaded bit. */
 public static void requested(IsoChunkMap map,IsoChunk chunk){
  IsoChunkMap.bSettingChunk.lock();try{
   if(chunk==null||cell==null||!cold.contains(chunk))return;
   for(IsoChunkMap actual:cell.chunkMap)if(actual==map){
    queueActivation(chunk);return;
   }
  }finally{IsoChunkMap.bSettingChunk.unlock();}
 }
 private static boolean queueActivation(IsoChunk chunk){
  if(IsoChunk.loadGridSquare.contains(chunk)){cold.remove(chunk);return true;}
  if(IsoChunk.loadGridSquare.size()>=32)return false;
  if(!IsoChunk.loadGridSquare.add(chunk))return false;
  cold.remove(chunk);return true;
 }
 public static void unloading(IsoChunkMap map){
  IsoChunkMap.bSettingChunk.lock();try{for(int i=0;i<states.length;i++)if(states[i]!=null&&states[i].owner.playerId==map.playerId)drop(i);}
  finally{IsoChunkMap.bSettingChunk.unlock();}
 }
 @LuaMethod(name="VSCAircraftRayLoadingTelemetry",global=true)
 public static String telemetry(BaseVehicle ignored){return telemetry();}
 public static String telemetry(){IsoChunkMap.bSettingChunk.lock();try{
  int leases=0;for(State s:states)if(s!=null)leases+=s.leases.size();return (enabled?1:0)+"|"+owned.size()+"|"+leases+"|"+cold.size();
 }finally{IsoChunkMap.bSettingChunk.unlock();}}
}
