package vsc.render;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.iso.IsoChunkMap;
import zombie.network.GameClient;
import zombie.vehicles.BaseVehicle;
import java.util.*;
import se.krka.kahlua.integration.annotations.LuaMethod;
/** Context-only speed budget for vanilla client chunk prediction. No readiness bypass. */
public final class AircraftStreaming {
 private AircraftStreaming() {}
 private record Prediction(BaseVehicle vehicle,IsoGameCharacter player,float x,float y,float speed){}
 private record Sample(float leadX,float leadY,float speed,int targetX,int targetY,boolean held,long at){}
 private static final ThreadLocal<ArrayDeque<Prediction>> predicting=new ThreadLocal<>();
 private static final StackWalker callers=StackWalker.getInstance(StackWalker.Option.RETAIN_CLASS_REFERENCE);
 private static final Map<BaseVehicle,Sample> samples=Collections.synchronizedMap(new WeakHashMap<>());
 public static void begin(IsoGameCharacter player) {
  BaseVehicle v=player==null?null:player.getVehicle();
  Prediction p=new Prediction(null,null,0,0,0);
  // This native method queries the global local player, even though it takes an argument.
  // Never alter another split-screen player's forecast through that mismatch.
  if(player==IsoPlayer.getInstance() && AircraftSpeed.registered(v) && v.getDriver()==player){
   var velocity=AircraftStreamingMotion.predictionVelocity(v);
   float x=velocity.x(),y=velocity.z(),length=(float)Math.hypot(x,y);
   if(Float.isFinite(length)){
    float cells=Math.max(0,(IsoChunkMap.chunkGridWidth/2-2)*8);
    // During a solo hold, centre the active window on the aircraft's missing
    // safety ring. The independent ray leases still preserve the forward cone.
    float speed=Math.min(length*3.6f,cells*5);
    if(!GameClient.client && AircraftStreamingMotion.waitingForChunks(v)){
     // The loading gate uses the rigid body's coordinates, not the seated
     // player's position, which can still lie in the previous chunk.
     var origin=v.jniTransform.origin;
     var world=zombie.core.physics.WorldSimulation.instance;
     x=origin.x+world.offsetX-player.getX();y=origin.z+world.offsetY-player.getY();
     length=(float)Math.hypot(x,y);
     if(!Float.isFinite(length)){x=0;y=0;length=0;}
     speed=length*5;
    }
    p=new Prediction(v,player,length>.001f?x/length:0,length>.001f?y/length:0,length>.001f?speed:0);
    if(AircraftTelemetry.isEnabled()){
     float leadX=p.x*p.speed/5,leadY=p.y*p.speed/5;
     samples.put(v,new Sample(leadX,leadY,p.speed,(int)Math.floor((player.getX()+Math.round(leadX))/8),
       (int)Math.floor((player.getY()+Math.round(leadY))/8),velocity.held(),System.nanoTime()));
    }
   }
  }
  var stack=predicting.get();if(stack==null){stack=new ArrayDeque<>();predicting.set(stack);}stack.push(p);
 }
 public static void end(){var stack=predicting.get();if(stack==null)return;if(!stack.isEmpty())stack.pop();if(stack.isEmpty())predicting.remove();}
 private static Prediction current(){var stack=predicting.get();return stack==null?null:stack.peek();}
 // Load callbacks may run inside ProcessChunkPos. Only its immediate getter
 // reads are virtual; callbacks must still see the real speed and facing.
 private static boolean nativeQuery(){return callers.walk(s->s.skip(3).findFirst().map(f->f.getDeclaringClass()==IsoChunkMap.class && f.getMethodName().equals("ProcessChunkPos")).orElse(false));}
 public static float predictionSpeed(BaseVehicle vehicle,float actual) {
  var p=current();return p!=null && p.vehicle==vehicle && vehicle!=null && nativeQuery()?p.speed:actual;
 }
 public static float direction(IsoGameCharacter player,float actual,boolean x){var p=current();return p!=null && p.player==player && player!=null && nativeQuery()?(x?p.x:p.y):actual;}
 public static void clearTelemetry(){samples.clear();}
 @LuaMethod(name="VSCAircraftPredictionTelemetry",global=true)
 public static String telemetry(BaseVehicle v){
  if(!AircraftTelemetry.isEnabled())return "";var s=samples.get(v);if(s==null)return "";
  return s.targetX+"|"+s.targetY+"|"+s.leadX+"|"+s.leadY+"|"+s.speed+"|"+(s.held?1:0)+"|"+(System.nanoTime()-s.at)*1e-6;
 }
}
