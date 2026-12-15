package vsc.render;
import java.util.*;
import org.joml.Vector3f;
import org.joml.Quaternionf;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.characters.IsoGameCharacter.TorchInfo;
import zombie.vehicles.*;
/** Lighting-only correction of the stock metre/floor mix; no physics or global torch changes. */
public final class AircraftLandingLight {
 private AircraftLandingLight() {}
 private static final Map<BaseVehicle,State> states=new WeakHashMap<>();
 private static final Map<BaseVehicle,Boolean> deployed=new WeakHashMap<>();
 @LuaMethod(name="VSCSetAircraftLandingLightsDeployed",global=true)
 public static synchronized void deployed(BaseVehicle vehicle,boolean value){if(vehicle!=null)deployed.put(vehicle,value);}
 private static final class State {boolean rest;final Map<String,Frozen> lamps=new HashMap<>();}
 private record Frozen(float x,float y,float z,float dx,float dy) {}
 private record Source(BaseVehicle owner,Vector3f local) {}
 private static final Map<String,Map<String,Vector3f>> offsets=new HashMap<>();
 @LuaMethod(name="VSCRegisterAircraftLandingLight",global=true)
 public static synchronized void register(String script,String part,double x,double y,double z) {
  if(script==null || !script.startsWith("Base.") || part==null || !part.startsWith("Headlight") || !Double.isFinite(x+y+z) || Math.abs(x)+Math.abs(y)+Math.abs(z)>100)throw new IllegalArgumentException("Invalid landing light");
  offsets.computeIfAbsent(script,k->new HashMap<>()).put(part,new Vector3f((float)-x,(float)y,(float)-z));
 }
 private record Lamp(BaseVehicle owner,int index,Vector3f local) {}
 private record Pose(Vector3f centre,Quaternionf rotation) {}
 private static final Map<TorchInfo,Source> sources=new WeakHashMap<>();
 private static final Map<Object,FrameLights> frames=new WeakHashMap<>();
 private static final class FrameLights {long number;final Map<Integer,Lamp> lamps=new HashMap<>(),spots=new HashMap<>();final Map<BaseVehicle,Pose> poses=new WeakHashMap<>();}
 private static FrameLights frame(Object frame){
  long number=((Number)AircraftRender.get(frame,"number")).longValue();
  FrameLights f=frames.get(frame);if(f==null || f.number!=number){f=new FrameLights();f.number=number;frames.put(frame,f);}return f;
 }
 private static Quaternionf camera(Quaternionf q){return new Quaternionf(-q.x,q.y,-q.z,q.w).normalize();}
 public static synchronized void write(Object scene,TorchInfo info,Object frame){
  Source source=sources.get(info);if(source==null)return;
  int index=((Number)AircraftRender.get(scene,"torchCount")).intValue()-1;
  float[] torches=(float[])AircraftRender.get(scene,"torches");int offset=index*11;
  if(index<0 || offset+10>=torches.length)return;
  // Torches.write adds a world-up hand-height and terrain lift. Neither is an
  // aircraft-local mounting point: inverse-rotating that result makes lamps orbit.
  Vector3f local=new Vector3f(source.local);
  FrameLights f=frame(frame);Lamp lamp=new Lamp(source.owner,index,local);f.lamps.put(index,lamp);apply(frame,f,lamp);
 }
 public static synchronized void align(Object frame,BaseVehicle owner,Vector3f centre,Quaternionf rotation){
  if(rotation==null)return;
  FrameLights f=frame(frame);f.poses.put(owner,new Pose(new Vector3f(centre),camera(rotation)));
  for(Lamp lamp:f.lamps.values())if(lamp.owner==owner)apply(frame,f,lamp);
  for(Lamp lamp:f.spots.values())if(lamp.owner==owner)applySpot(frame,f,lamp);
 }
 public static synchronized boolean allowed(VehiclePart part){
  if(part==null || part.getVehicle()==null)return true;
  if(Boolean.FALSE.equals(deployed.get(part.getVehicle())))return false;
  var registered=offsets.get(part.getVehicle().getScript().getFullName());
  return registered==null || registered.containsKey(part.getId());
 }
 public static int spotStart(Object frame){return ((Number)AircraftRender.get(AircraftRender.get(AircraftRender.get(frame,"scene"),"spots"),"lampCount")).intValue();}
 /** Viewpoint headlights are 24-float spots, not the separate 11-float torch list. */
 public static synchronized void spots(Object frame,BaseVehicle vehicle,int first){
  var registered=offsets.get(vehicle.getScript().getFullName());if(registered==null || AircraftRender.profile(vehicle)==null)return;
  int end=spotStart(frame),index=first;FrameLights f=frame(frame);
  for(int i=0;i<vehicle.getLightCount() && index<end;i++){
   VehiclePart part=vehicle.getLightByIndex(i);if(part==null || part.getLight()==null || !part.getLight().getActive())continue;
   if(!allowed(part))continue;
   Vector3f local=registered.get(part.getId());
   if(local!=null){Lamp lamp=new Lamp(vehicle,index,new Vector3f(local));f.spots.put(index,lamp);applySpot(frame,f,lamp);}
   index++;
  }
 }
 private static void applySpot(Object frame,FrameLights f,Lamp lamp){
  Pose pose=f.poses.get(lamp.owner);if(pose==null)return;
  Object spots=AircraftRender.get(AircraftRender.get(frame,"scene"),"spots");
  float[] data=(float[])AircraftRender.get(spots,"lamps");int at=lamp.index*24;
  if(lamp.index>=((Number)AircraftRender.get(spots,"lampCount")).intValue() || at+23>=data.length)return;
  Vector3f p=new Quaternionf(pose.rotation).transform(new Vector3f(lamp.local)).add(pose.centre);
  Vector3f direction=new Quaternionf(pose.rotation).transform(new Vector3f(0,0,-1)),up=new Quaternionf(pose.rotation).transform(new Vector3f(0,1,0));
  data[at]=p.x;data[at+1]=p.y;data[at+2]=p.z;
  for(int j=0;j<3;j++){data[at+4+j]=direction.get(j);data[at+12+j]=up.get(j);data[at+16+j]=direction.get(j);}
  int shadow=(int)data[at+11];
  float[] maps=(float[])AircraftRender.get(spots,"carMaps");int map=shadow*11;
  if(shadow>0 && map+10<maps.length){for(int j=0;j<3;j++){maps[map+2+j]=p.get(j);maps[map+5+j]=direction.get(j);}maps[map]=1;}
 }
 private static void apply(Object frame,FrameLights f,Lamp lamp){
  Pose pose=f.poses.get(lamp.owner);if(pose==null)return;
  Object scene=AircraftRender.get(frame,"scene");float[] torches=(float[])AircraftRender.get(scene,"torches");int offset=lamp.index*11;
  if(lamp.index>=((Number)AircraftRender.get(scene,"torchCount")).intValue() || offset+10>=torches.length)return;
  Vector3f p=new Quaternionf(pose.rotation).transform(new Vector3f(lamp.local)).add(pose.centre);
  Vector3f d=new Quaternionf(pose.rotation).transform(new Vector3f(0,0,-1));
  torches[offset]=p.x;torches[offset+1]=p.y;torches[offset+2]=p.z;
  torches[offset+4]=d.x;torches[offset+5]=d.y;torches[offset+6]=d.z;
 }
 @LuaMethod(name="VSCSetAircraftLightRest",global=true)
 public static synchronized void rest(BaseVehicle vehicle,boolean rest) {
  if(vehicle==null)return;
  if(!rest){states.remove(vehicle);return;}
  states.computeIfAbsent(vehicle,k->new State()).rest=true;
 }
 public static synchronized void correct(TorchInfo info,VehiclePart part) {
  sources.remove(info);
  if(!allowed(part)){info.strength=0;return;}
  BaseVehicle v=part==null?null:part.getVehicle();
  if(v==null || AircraftRender.profile(v)==null || part.getLight()==null || !part.getId().startsWith("Headlight"))return;
  float origin=v.getWorldPos(0,0,0,new Vector3f()).z;
  // TorchInfo.set adds a rotated metre offset directly to a Z measured in floors.
  info.z=origin+(info.z-origin)/AircraftRender.HEIGHT_SCALE;
  var configured=offsets.get(v.getScript().getFullName());
  Vector3f local=configured==null?null:configured.get(part.getId());
  if(local==null){var e=v.getScript().getExtents();var o=part.getLight().offset;local=new Vector3f(-o.x*e.x/2,0,-o.y*e.z/2);}
  sources.put(info,new Source(v,new Vector3f(local)));
  State s=states.get(v);if(s==null || !s.rest)return;
  if(!part.getLight().getActive()){s.lamps.remove(part.getId());return;}
  Frozen f=s.lamps.get(part.getId());
  if(f==null || Math.hypot(info.x-f.x,info.y-f.y)>.15 || Math.abs(info.z-f.z)*AircraftRender.HEIGHT_SCALE>.15 || Math.hypot(info.angleX-f.dx,info.angleY-f.dy)>.025) {
   s.lamps.put(part.getId(),new Frozen(info.x,info.y,info.z,info.angleX,info.angleY));return;
  }
  info.x=f.x;info.y=f.y;info.z=f.z;info.angleX=f.dx;info.angleY=f.dy;
 }
}
