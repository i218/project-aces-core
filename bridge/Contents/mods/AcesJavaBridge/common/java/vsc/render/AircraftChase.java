package vsc.render;

import java.lang.reflect.Method;
import java.util.Collections;
import java.util.Map;
import java.util.WeakHashMap;
import org.joml.Quaternionf;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import zombie.vehicles.BaseVehicle;

/** Snapshot-only aircraft chase camera. No simulation or Viewpoint input/settings writes. */
public final class AircraftChase {
    public static final float RESPONSE_SECONDS=.12f;
    public static final float PITCH=(float)Math.toRadians(-8);
    private static final float MAX_ZOOM=4.5f;
    private static final Map<BaseVehicle,Follow> follows=Collections.synchronizedMap(new WeakHashMap<>());
    private static final Map<Object,Pose> shots=Collections.synchronizedMap(new WeakHashMap<>());
    private record Placed(Object frame,long number,Object shot,Object scene,Vector3f eye,Vector3f direction,Vector3f up) {
        boolean current(){return AircraftCameraFrame.frameNumber(frame)==number;}
    }
    private static final ThreadLocal<Placed> placed=new ThreadLocal<>();
    private static Method moved;
    private record Trace(Method reach,Method clear) {}
    private static volatile Trace trace;
    private static final class Follow {
        final Quaternionf rotation=new Quaternionf();
        long nanos;
        float orbitYaw,orbitPitch,inputYaw,inputPitch;
        long lookedAt;
        boolean pendingLook;
        float zoom=1;
    }
    private record Pose(Quaternionf rotation,Quaternionf target,float yaw,float pitch,float inputYaw,float inputPitch,boolean manual,boolean airborne,float radius,float groundHeight) {}
    private AircraftChase() {}

    public static void begin(Object frame,BaseVehicle vehicle) throws Exception {
        // atHead is not guaranteed to run in every Viewpoint camera mode. Release
        // reused frame ownership here as well, before any final camera override.
        // Seated/grounded capture can skip atHead/eye entirely. Bind the final
        // renderer here too, or it falls back to the stock short car camera.
        AircraftCameraFrame.begin(frame,vehicle);
        shots.remove(AircraftRender.get(frame,"cameraShot"));
        boolean on=Class.forName("viewpoint.core.View").getField("thirdPerson").getBoolean(null);
        if(!on && vehicle!=null && !AircraftRender.freeCamera(frame)) {
            long moved=((Number)Class.forName("viewpoint.input.Look").getMethod("movedNanos").invoke(null)).longValue();
            AircraftCockpit.capture(frame,vehicle,System.nanoTime(),moved);
        } else AircraftCockpit.forget(frame,vehicle);
        if(!on || vehicle==null || AircraftRender.freeCamera(frame)) {
            shots.remove(AircraftRender.get(frame,"cameraShot"));
            if(vehicle!=null)follows.remove(vehicle);
            return;
        }
        if(moved==null)moved=Class.forName("viewpoint.input.Look").getMethod("movedNanos");
        capture(frame,vehicle,System.nanoTime(),((Number)moved.invoke(null)).longValue());
    }

    // Explicit time inputs make smoothing and look-release tests deterministic.
    public static void capture(Object frame,BaseVehicle vehicle,long now,long lookedAt) {
        Object shot=AircraftRender.get(frame,"cameraShot");
        Placed previous=placed.get();if(previous!=null && previous.shot==shot)placed.remove();
        var profile=AircraftRender.profile(vehicle);
        if(profile==null || AircraftRender.freeCamera(frame)) {shots.remove(shot);return;}
        Quaternionf target=vehicle.jniTransform.getRotation(new Quaternionf());
        if(!finite(target) || target.lengthSquared()<1e-8f) {shots.remove(shot);return;}
        target.normalize();
        Follow state=follows.computeIfAbsent(vehicle,v->new Follow());
        boolean first=state.nanos==0;
        float dt=first ? 0:(now-state.nanos)*1e-9f;
        boolean reset=state.nanos==0 || dt<0 || dt>.5f;
        float blend=reset ? 1:1-(float)Math.exp(-Math.min(dt,.1f)/RESPONSE_SECONDS);
        if(reset)state.rotation.set(target);else state.rotation.slerp(target,blend).normalize();
        state.nanos=now;
        float yaw=AircraftRender.number(frame,"viewYaw"),pitch=AircraftRender.number(frame,"viewPitch");
        if(first) {
            Vector3f forward=target.transform(new Vector3f(0,0,1));
            if(lookedAt>0 && now>=lookedAt && now-lookedAt<100_000_000L && forward.x*forward.x+forward.z*forward.z>1e-6f)
                state.orbitYaw=wrap(yaw-(float)Math.atan2(forward.z,forward.x));
            if(lookedAt>0 && now>=lookedAt && now-lookedAt<100_000_000L)state.orbitPitch=clamp(pitch-PITCH,-1.3f,1.3f);
        } else {
            // viewYaw/pitch are a frame snapshot; movedNanos is sampled later.
            // A mouse update between those reads must not be consumed before
            // its angle reaches the next frame, or the orbit snaps back.

            // Look angles also change through Viewpoint vehicle-follow/held-look logic.
            // Only a real input stamp may modify the aircraft-relative orbit.
            if(lookedAt>state.lookedAt)state.pendingLook=true;
            if(state.pendingLook && now>=lookedAt && now-lookedAt<=250_000_000L) {
                float dy=wrap(yaw-state.inputYaw),dp=pitch-state.inputPitch;
                if(Math.abs(dy)+Math.abs(dp)>1e-6f) {
                    state.orbitYaw=wrap(state.orbitYaw+dy);
                    state.orbitPitch=clamp(state.orbitPitch+dp,-1.3f,1.3f);
                    state.pendingLook=false;
                }
            } else state.pendingLook=false;
        }
        state.inputYaw=yaw;state.inputPitch=pitch;state.lookedAt=lookedAt;
        boolean manual=true; // Preserve aircraft-relative orbit; idle never recentres it.
        shots.put(shot,new Pose(new Quaternionf(state.rotation),new Quaternionf(target),state.orbitYaw,state.orbitPitch,yaw,pitch,manual,AircraftRender.elevated(vehicle),profile.radius(),vehicle.jniTransform.origin.y-vehicle.getZ()*AircraftRender.HEIGHT_SCALE));
    }
    public static float distance(BaseVehicle vehicle) {
        var profile=AircraftRender.profile(vehicle);
        if(profile==null)return 0;
        Follow state=follows.computeIfAbsent(vehicle,v->new Follow());
        return profile.radius()*2.6f*state.zoom;
    }
    public static boolean zoom(BaseVehicle vehicle,int wheel) {
        if(AircraftRender.profile(vehicle)==null || wheel==0)return false;
        Follow state=follows.computeIfAbsent(vehicle,v->new Follow());
        // Keep the camera outside the airframe even at its closest setting.
        state.zoom=clamp(state.zoom*(float)Math.exp(-clamp(wheel,-10,10)*.12f),.65f,MAX_ZOOM);
        return true;
    }
    public static boolean recenter(BaseVehicle vehicle) {
        if(AircraftRender.profile(vehicle)==null)return false;
        Follow state=follows.computeIfAbsent(vehicle,v->new Follow());
        state.orbitYaw=state.orbitPitch=0;
        return true;
    }
    public static void lens(Object frame,float aspect) throws Exception {
        if(!shots.containsKey(AircraftRender.get(frame,"cameraShot")) || AircraftRender.freeCamera(frame))return;
        Class<?> view=Class.forName("viewpoint.core.View");
        float fov=((Number)view.getMethod("fovY",boolean.class).invoke(null,true)).floatValue();
        AircraftRender.put(AircraftRender.get(frame,"cameraShot"),"fovY",fov);
        view.getField("frameFovY").setFloat(null,fov);
        ((Matrix4f)AircraftRender.get(AircraftRender.get(frame,"scene"),"projection")).setPerspective(fov,aspect,.05f,400f);
    }
    public static void anchor(Object shot,float heightDelta,Quaternionf modelRotation) {
        synchronized(shots) {
            Pose p=shots.get(shot);if(p==null)return;
            // Match the airframe presented in this frame. Its angular motion
            // must not be combined with lag sampled from a different tick.
            Quaternionf target=modelRotation==null?p.target:new Quaternionf(modelRotation);
            Quaternionf rotation=modelRotation==null?p.rotation:new Quaternionf(target);
            shots.put(shot,new Pose(rotation,target,p.yaw,p.pitch,p.inputYaw,p.inputPitch,p.manual,p.groundHeight+heightDelta>AircraftRender.HEIGHT_SCALE,p.radius,p.groundHeight+heightDelta));
        }
    }
    public static void finish(Object frame) {
        Object shot=AircraftRender.get(frame,"cameraShot");
        if(!(Boolean)AircraftRender.get(shot,"on") || AircraftRender.freeCamera(frame))shots.remove(shot);
    }
    public static void forget(Object frame,BaseVehicle vehicle) {
        shots.remove(AircraftRender.get(frame,"cameraShot"));
        Placed previous=placed.get();if(previous!=null && previous.frame==frame)placed.remove();
        if(vehicle!=null)follows.remove(vehicle);
    }
    private static boolean finite(Quaternionf q) {return Float.isFinite(q.x)&&Float.isFinite(q.y)&&Float.isFinite(q.z)&&Float.isFinite(q.w);}
    private static float wrap(float value) {return (float)Math.atan2(Math.sin(value),Math.cos(value));}
    private static float clamp(float value,float low,float high) {return Math.max(low,Math.min(high,value));}
    private static Quaternionf orientation(Pose pose,float yaw,float pitch,float distance) {
        float orbitYaw=pose.yaw+(pose.manual?wrap(yaw-pose.inputYaw):0);
        float orbitPitch=pose.pitch+(pose.manual?pitch-pose.inputPitch:0);
        // Keep the orbit level with the world. Body roll and pitch should turn the
        // aircraft in the view, not swing an external camera through the ground.
        Vector3f forward=pose.rotation.transform(new Vector3f(0,0,1));
        float heading=forward.x*forward.x+forward.z*forward.z>1e-6f
                ? (float)Math.atan2(forward.x,forward.z) : (float)Math.PI/2-pose.inputYaw;
        float elevation=clamp(PITCH+orbitPitch,-1.55f,1.55f);
        Quaternionf q=new Quaternionf().rotationY(heading-orbitYaw).rotateX(-elevation);
        if(!pose.airborne && distance>0) {
            Vector3f d=q.transform(new Vector3f(0,0,1)),u=q.transform(new Vector3f(0,1,0));
            float maxY=clamp((pose.groundHeight-.45f)/distance+.04f*u.y,-.95f,.95f);
            if(d.y>maxY) {
                Vector3f horizontal=new Vector3f(d.x,0,d.z);
                if(horizontal.lengthSquared()<1e-8f)horizontal.set(0,0,1);
                horizontal.normalize().mul((float)Math.sqrt(1-maxY*maxY));
                Vector3f target=new Vector3f(horizontal.x,maxY,horizontal.z);
                q.premul(new Quaternionf().rotationTo(d,target)).normalize();
            }
        }
        return q;
    }
    private static Vector3f camera(Vector3f v) {return v.set(-v.x,v.y,-v.z);}
    private static float exitFraction(float start,float end,float max) {
        float delta=end-start;
        if(delta>0 && end>=max)return (max-start)/delta;
        if(delta<0 && end<0)return -start/delta;
        return 1f;
    }
    // Viewpoint's car boom treats the edge of its two-level snapshot as
    // solid. Trace only the part inside that snapshot and keep the requested
    // distance when it contains no obstruction.
    private static float capturedReach(Trace tracing,Object squares,Vector3f from,Vector3f to) throws Exception {
        float side=AircraftRender.number(squares,"side"),height=2*AircraftRender.HEIGHT_SCALE;
        if(from.x<0 || from.x>=side || from.y<0 || from.y>=height || from.z<0 || from.z>=side)return 1f;
        float limit=Math.min(exitFraction(from.x,to.x,side),
                    Math.min(exitFraction(from.y,to.y,height),exitFraction(from.z,to.z,side)));
        if(limit<=0)return 1f;
        float sample=limit<1f || to.x>=side || to.y>=height || to.z>=side
                ? Math.max(0,limit-.001f/from.distance(to)) : 1f;
        if(sample<=0)return 1f;
        Vector3f end=new Vector3f(from).lerp(to,sample);
        float hit=((Number)tracing.reach.invoke(null,squares,from.x,from.z,from.y,end.x,end.z,end.y)).floatValue();
        return hit<1f ? sample*clamp(hit,0f,1f) : 1f;
    }
    public static boolean direction(Object shot,float yaw,float pitch,float[] dir,float[] up) {
        Placed captured=placed.get();
        boolean current=captured!=null && captured.shot==shot && captured.current();
        if(!(Boolean)AircraftRender.get(shot,"on"))return false;
        Vector3f d,u;
        if(current){d=captured.direction;u=captured.up;}
        else {
            Pose pose=shots.get(shot);if(pose==null)return false;
            Quaternionf q=orientation(pose,yaw,pitch,AircraftRender.number(shot,"distance"));
            d=camera(q.transform(new Vector3f(0,0,1)));
            u=camera(q.transform(new Vector3f(0,1,0)));
        }
        dir[0]=d.x;dir[1]=d.y;dir[2]=d.z;
        up[0]=u.x;up[1]=u.y;up[2]=u.z;
        return true;
    }
    // Final renderer and light/culling inputs must use the SAME render-thread placement.
    // No physics coordinates, global Look settings or another vehicle are changed.
    public static boolean finalView(Object scene,Matrix4f view,float[] eye) throws Exception {
        Placed p=placed.get();
        if(p==null || p.scene!=scene || !p.current() || !AircraftCameraFrame.active(p.frame) || !(Boolean)AircraftRender.get(p.shot,"on") || AircraftRender.freeCamera(p.frame))return false;
        view.setLookAt(p.eye,new Vector3f(p.eye).add(p.direction),p.up);
        Matrix4f cull=(Matrix4f)AircraftRender.field(Class.forName("viewpoint.render.WorldRenderer"),"cullView").get(null);
        cull.set(view);
        eye[0]=p.eye.x;eye[1]=p.eye.y;eye[2]=p.eye.z;
        return true;
    }
    public static boolean place(Object frame,float yaw,float pitch,float[] out) throws Exception {
        return place(frame,AircraftRender.get(frame,"cameraShot"),yaw,pitch,out);
    }
    public static boolean place(Object frame,Object shot,float yaw,float pitch,float[] out) throws Exception {
        Object capturedShot=AircraftRender.get(frame,"cameraShot");
        Pose pose=shots.get(capturedShot);
        if(pose==null || !AircraftCameraFrame.active(frame) || !(Boolean)AircraftRender.get(shot,"on"))return false;
        // SceneDrawer passes a temporary copy of the shot and blends its stock car
        // framing. The airframe in this scene uses the captured, unblended pivot.
        float distance=AircraftRender.number(capturedShot,"distance");
        if(!Float.isFinite(distance) || distance<=0)return false;
        Quaternionf q=orientation(pose,yaw,pitch,distance);
        Vector3f dir=camera(q.transform(new Vector3f(0,0,1))),up=camera(q.transform(new Vector3f(0,1,0)));
        Vector3f pivot=new Vector3f(AircraftRender.number(capturedShot,"pivotX"),AircraftRender.number(capturedShot,"pivotY"),AircraftRender.number(capturedShot,"pivotZ"));
        Vector3f eye=new Vector3f(pivot).fma(-distance,dir).fma(distance*.04f,up);
        Vector3f wanted=new Vector3f(eye);
        if(!pose.airborne) {
            // Trace the rotated segment, not the stock car's level boom. Only captured ground tiles are available.
            Object squares=AircraftRender.get(frame,"cameraSquares");
            Class<?> boom=Class.forName("viewpoint.camera.Boom");
            Trace tracing=trace;
            if(tracing==null) {
                Method reach=boom.getDeclaredMethod("reach",squares.getClass(),float.class,float.class,float.class,float.class,float.class,float.class);reach.setAccessible(true);
                Method clear=boom.getDeclaredMethod("keepClear",squares.getClass(),float[].class);clear.setAccessible(true);
                trace=tracing=new Trace(reach,clear);
            }
            float x=AircraftRender.number(frame,"camX")-AircraftRender.number(squares,"x");
            float z=AircraftRender.number(frame,"camY")-AircraftRender.number(squares,"y");
            float h=(AircraftRender.number(frame,"camZ")-AircraftRender.number(squares,"level"))*AircraftRender.HEIGHT_SCALE;
            float fraction=capturedReach(tracing,squares,new Vector3f(x-pivot.x,h+pivot.y,z-pivot.z),
                    new Vector3f(x-eye.x,h+eye.y,z-eye.z));
            if(fraction<1f) {
                eye.set(pivot).lerp(wanted,fraction);
                float[] world={x-eye.x,z-eye.z,h+eye.y};tracing.clear.invoke(null,squares,world);
                eye.set(x-world[0],world[2]-h,z-world[1]);
            }
            // Captured car tiles cover two levels and may block at the pivot itself.
            // Never pull an aircraft camera inside the airframe to honor that short trace.
            if(eye.distance(pivot)<pose.radius*1.1f)eye.set(wanted);
        }
        placed.set(new Placed(frame,AircraftCameraFrame.frameNumber(frame),shot,AircraftRender.get(frame,"scene"),new Vector3f(eye),new Vector3f(dir),new Vector3f(up)));
        out[0]=eye.x;out[1]=eye.y;out[2]=eye.z;
        AircraftTelemetry.placed(frame,out);
        return true;
    }
}
