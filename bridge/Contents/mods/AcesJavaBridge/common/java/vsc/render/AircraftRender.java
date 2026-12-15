package vsc.render;

import java.lang.reflect.Field;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import org.joml.Vector3f;
import org.joml.Quaternionf;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.characters.IsoGameCharacter;
import zombie.iso.*;
import zombie.core.textures.ColorInfo;
import zombie.vehicles.BaseVehicle;

/** Render-only aircraft compatibility. Never writes world/body/player positions. */
public final class AircraftRender {
    public static final float HEIGHT_SCALE=2.44949f;
    // Optional Java Bridge restores the elevated-aircraft isometric fallback.
    public static final boolean ISOMETRIC_FALLBACK_ENABLED=true;
    public record Profile(float x,float y,float z,float radius) {}
    private static final Map<String,Profile> profiles=new ConcurrentHashMap<>();
    private static final Map<Class<?>,Map<String,Field>> fields=new ConcurrentHashMap<>();
    private static final ThreadLocal<Set<BaseVehicle>> drawn=ThreadLocal.withInitial(() -> Collections.newSetFromMap(new IdentityHashMap<>()));
    private static final ThreadLocal<Set<IsoGameCharacter>> crewDrawn=ThreadLocal.withInitial(() -> Collections.newSetFromMap(new IdentityHashMap<>()));
    public static final ThreadLocal<BaseVehicle> cameraVehicle=new ThreadLocal<>();
    private static final Set<String> failures=ConcurrentHashMap.newKeySet();
    private AircraftRender() {}
    @LuaMethod(name="VSCRegisterAircraftRender",global=true)
    public static void register(String script,double x,double y,double z,double radius) {
        if(script==null || !script.startsWith("Base.") || !Double.isFinite(x+y+z+radius) || radius<=0 || radius>100)throw new IllegalArgumentException("Invalid aircraft render profile");
        profiles.put(script,new Profile((float)x,(float)y,(float)z,(float)radius));
    }
    private static volatile boolean luaPresentation;
    static boolean javaPresentation() {return !luaPresentation;}
    static boolean javaSimulation() {
        return !luaPresentation || zombie.network.GameClient.client || zombie.network.GameServer.server;
    }
    @LuaMethod(name="VSCSetDebugLuaFlightMode",global=true)
    public static boolean setDebugLuaFlightMode(boolean enabled) {
        if(zombie.network.GameServer.server || enabled && !zombie.core.Core.debug) return false;
        if(luaPresentation==enabled) return true;
        if(enabled && !zombie.network.GameClient.client) AircraftRayLoading.setEnabled(false);
        luaPresentation=enabled;
        AircraftIsoView.reset();
        return true;
    }
    public static Profile profile(BaseVehicle v) {return !javaPresentation() || v==null || v.getScript()==null ? null:profiles.get(v.getScript().getFullName());}
    public static BaseVehicle aircraft(IsoGameCharacter p) {BaseVehicle v=p==null ? null:p.getVehicle();return profile(v)==null ? null:v;}
    public static float altitude(BaseVehicle v) {return v.jniTransform.origin.y/HEIGHT_SCALE;}
    public static boolean elevated(BaseVehicle v) {return profile(v)!=null && Float.isFinite(altitude(v)) && altitude(v)-v.getZ()>1;}
    @LuaMethod(name="VSCIsIsometricView",global=true)
    public static boolean isIsometricView() {return !viewpointEnabled();}
    public static boolean physicallyOnScreen(IsoObject object) {
        BaseVehicle v=object instanceof BaseVehicle aircraft ? aircraft : object instanceof IsoGameCharacter crew ? aircraft(crew) : null;
        Profile profile=profile(v);if(profile==null || viewpointEnabled())return false;
        IsoGameCharacter viewer=IsoCamera.getCameraCharacter();
        if(viewer!=null && viewer.getVehicle()==v)return true;
        float height=altitude(v);if(!Float.isFinite(height))return false;
        if(AircraftIsoView.active())height=AircraftIsoView.heightFor(v,height*HEIGHT_SCALE)/HEIGHT_SCALE;
        float x=IsoUtils.XToScreen(v.getX(),v.getY(),height,0)-IsoCamera.frameState.offX;
        float y=IsoUtils.YToScreen(v.getX(),v.getY(),height,0)-IsoCamera.frameState.offY;
        float margin=profile.radius*128;
        return x>=-margin && y>=-margin && x<=IsoCamera.frameState.offscreenWidth+margin && y<=IsoCamera.frameState.offscreenHeight+margin;
    }
    public static void beginIso() {if(ISOMETRIC_FALLBACK_ENABLED){drawn.get().clear();crewDrawn.get().clear();}}
    public static void seenCrew(IsoGameCharacter character) {if(ISOMETRIC_FALLBACK_ENABLED && aircraft(character)!=null && !viewpointEnabled())crewDrawn.get().add(character);}
    public static void seen(BaseVehicle v) {if(ISOMETRIC_FALLBACK_ENABLED)drawn.get().add(v);}
    public static boolean viewpointEnabled() {
        try {return Class.forName("viewpoint.core.View",false,AircraftRender.class.getClassLoader()).getField("enabled").getBoolean(null);}
        catch(ClassNotFoundException e){return false;}
        catch(Exception e){failure("Viewpoint detection",e);return false;}
    }
    public static void finishIso(IsoCell cell) {
        if(!ISOMETRIC_FALLBACK_ENABLED || viewpointEnabled())return;
        int pn=IsoCamera.frameState.playerIndex;
        IsoGameCharacter p=IsoCamera.getCameraCharacter();
        for(BaseVehicle v:cell.getVehicles()) {
            if(!elevated(v))continue;
            boolean own=p!=null && p.getVehicle()==v;
            IsoGridSquare square=v.getCurrentSquare();
            if(!own && (square==null || !square.isSeen(pn)))continue;
            float shown=AircraftIsoView.active()?AircraftIsoView.heightFor(v,v.jniTransform.origin.y)/HEIGHT_SCALE:altitude(v);
            float x=IsoUtils.XToScreen(v.getX(),v.getY(),shown,0)-IsoCamera.frameState.offX;
            float y=IsoUtils.YToScreen(v.getX(),v.getY(),shown,0)-IsoCamera.frameState.offY;
            float margin=profile(v).radius*128;
            if(!own && (x < -margin || y < -margin || x>IsoCamera.frameState.offscreenWidth+margin || y>IsoCamera.frameState.offscreenHeight+margin))continue;
            if(own){v.setAlpha(pn,1);v.setTargetAlpha(pn,1);}
            ColorInfo light=square==null ? new ColorInfo(.7f,.7f,.7f,1):square.getLightInfo(pn);
            if(!drawn.get().contains(v))v.render(v.getX(),v.getY(),v.getZ(),light,true,false,null);
            // isOnScreen is only a geometric eligibility test. The ground-square
            // pass can omit crew even when the visibility advice returns true.
            // Submit missing occupants in this world pass, alongside the aircraft.
            for(int seat=0;seat<v.getMaxPassengers();seat++) {
                IsoGameCharacter crew=v.getCharacter(seat);
                if(crew==null || crewDrawn.get().contains(crew) || !v.showPassenger(seat))continue;
                if(own){crew.setAlpha(pn,1);crew.setTargetAlpha(pn,1);}
                crew.render(crew.getX(),crew.getY(),crew.getZ(),light,true,false,null);
            }
            // No stock ground shadow high in the air. Native renderer still handles grounded aircraft.
        }
    }
    public static Object get(Object o,String name) {
        try {return field(o.getClass(),name).get(o);}catch(Exception e){throw new IllegalStateException(name,e);}
    }
    public static float number(Object o,String name) {return ((Number)get(o,name)).floatValue();}
    public static void put(Object o,String name,Object value) {
        try {field(o.getClass(),name).set(o,value);}catch(Exception e){throw new IllegalStateException(name,e);}
    }
    public static Field field(Class<?> c,String name) {
        return fields.computeIfAbsent(c,k->new ConcurrentHashMap<>()).computeIfAbsent(name,k->{
            try {Field f=c.getDeclaredField(k);f.setAccessible(true);return f;}catch(Exception e){throw new IllegalStateException(c.getName()+"."+k,e);}
        });
    }
    public static boolean freeCamera(Object frame) {return (Boolean)get(frame,"onCamera");}
    public static Vector3f seatEye(BaseVehicle vehicle,int seat) {
        Profile p=profile(vehicle);
        if(seat>0) {
            var position=vehicle.getPassengerPosition(seat,"inside");
            if(position!=null)return new Vector3f(position.getOffset()).add(0,.65f,0);
        }
        return new Vector3f(p.x,p.y,p.z);
    }
    public static void eye(IsoGameCharacter player,Object frame) {
        BaseVehicle v=aircraft(player);AircraftCameraFrame.begin(frame,v);if(v==null || freeCamera(frame))return;
        Vector3f localEye=seatEye(v,v.getSeat(player));
        try {
            Class<?> seated=Class.forName("viewpoint.input.SeatedEye");
            long number=((Number)get(frame,"number")).longValue();
            String type=v.getScript().getFullName();
            float height;
            // offset() initializes a vehicle setting and consumes its Save button.
            // Calling it twice for the same frame resets unsaved slider changes.
            if(type.equals(field(seated,"vehicle").get(null)) && field(seated,"seatedFrame").getLong(null)==number) {
                Object setting=field(seated,"HEIGHT").get(null);
                height=((Number)setting.getClass().getMethod("get").invoke(setting)).floatValue();
            } else height=((Number)seated.getMethod("offset",String.class,long.class).invoke(null,type,number)).floatValue();
            if(Float.isFinite(height))localEye.y+=height;
        } catch(ReflectiveOperationException e){failure("aircraft seated eye setting",e);}
        AircraftCameraFrame.localEye(frame,localEye);
        // getWorldPos adds local metres to an origin in floors: convert only the origin.
        Vector3f offset=v.jniTransform.basis.transform(new Vector3f(localEye));
        put(frame,"eyeX",-(v.getX()+offset.x-number(frame,"camX")));
        put(frame,"eyeY",v.jniTransform.origin.y+offset.y-number(frame,"camZ")*HEIGHT_SCALE);
        put(frame,"eyeZ",-(v.getY()+offset.z-number(frame,"camY")));
        put(frame,"eyeLean",0f);
    }
    public static void tilt(Object frame,BaseVehicle v) {
        if(profile(v)==null || freeCamera(frame))return;
        tilt(frame,v.jniTransform.getRotation(new Quaternionf()));
    }
    static void tilt(Object frame,Quaternionf q) {
        Vector3f forward=q.transform(new Vector3f(0,0,1));
        float heading=(float)Math.atan2(forward.x,forward.z);
        // Remove heading, already controlled by Viewpoint's free look; conjugate
        // pitch/roll into Viewpoint's (-east,up,-south) camera coordinates.
        Quaternionf local=new Quaternionf().rotationY(-heading).mul(q).normalize();
        float[] target=(float[])get(frame,"seatTilt");
        target[0]=-local.x;target[1]=local.y;target[2]=-local.z;target[3]=local.w;
    }
    public static void pivot(Object frame,IsoGameCharacter player,double[] out) {
        BaseVehicle v=aircraft(player);if(v==null || freeCamera(frame))return;
        out[0]=v.getX();out[1]=v.getY();out[2]=v.jniTransform.origin.y;
    }
    public static void prepareChase(Object step) {
        BaseVehicle v=cameraVehicle.get();if(v==null)return;
        float distance=AircraftChase.distance(v);if(distance<=0)return;
        Object mix=get(get(step,"rig"),"mix");
        float base=number(step,"base");
        try {
            java.lang.reflect.Method sized=step.getClass().getDeclaredMethod("sized",float.class);sized.setAccessible(true);
            float factor=((Number)sized.invoke(null,base)).floatValue()*number(mix,"distance");
            if(factor>0.01f)put(step,"farther",distance/factor);
        }catch(Exception e){throw new IllegalStateException("Aircraft boom",e);}
    }
    public static void chase(Object frame) {
        BaseVehicle v=cameraVehicle.get();if(v==null || freeCamera(frame))return;
        float distance=AircraftChase.distance(v);if(distance<=0)return;
        Object shot=get(frame,"cameraShot");
        if(!AircraftCameraFrame.chaseAligned(frame)) {
            put(shot,"pivotX",-(v.getX()-number(frame,"camX")));
            put(shot,"pivotY",v.jniTransform.origin.y-number(frame,"camZ")*HEIGHT_SCALE);
            put(shot,"pivotZ",-(v.getY()-number(frame,"camY")));
        }
        put(shot,"distance",distance);
        // AircraftChase.place owns its rotated ground collision trace as well
        // as the minimum external radius. Do not apply the car boom a second time.
        put(shot,"limit",distance);
        put(shot,"side",0f);put(shot,"fromLeft",.5f);put(shot,"fromTop",.45f);
        stabilise(shot);
    }
    public static void stabilise(Object shot) {
        for(String n:new String[]{"addYaw","addPitch","addRoll","addRight","addUp","addBack"})put(shot,n,0f);
    }
    public static void failure(String place,Throwable t) {
        String key=place+":"+t.getClass().getName();if(failures.add(key))System.out.println("[VSC] render adapter unavailable at "+place+": "+t);
    }
}
