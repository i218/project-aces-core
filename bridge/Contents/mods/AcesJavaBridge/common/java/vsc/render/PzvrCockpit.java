package vsc.render;

import java.lang.reflect.Constructor;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.util.List;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.characters.IsoPlayer;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import zombie.vehicles.BaseVehicle;

/**
 * As-is compatibility adapter for PZVR 0.2.1. These are PZVR internals and may
 * change. A mismatched build drops VR input and keeps the stock flight controls.
 */
public final class PzvrCockpit {
    private static final long MAX_AGE = 250_000_000L;
    private static final int LEFT = 0, RIGHT = 1;
    private static final String[] IDS = {"aces.throttle", "aces.stick"};
    // F-16 model-space grip centers and pivots from MotionDefinition and its meshes.
    private static final Vector3f THROTTLE = new Vector3f(.365f, .298f, 4.322f);
    private static final Vector3f THROTTLE_PIVOT = new Vector3f(.49f, .12f, 4.29f);
    private static final Vector3f STICK = new Vector3f(-.286f, .332f, 4.444f);
    private static final Vector3f STICK_PIVOT = new Vector3f(-.28719f, .18727f, 4.39514f);

    private record Pilot(BaseVehicle vehicle, float throttle, long time) {}
    private record Draw(BaseVehicle vehicle, Matrix4f modelToRendered, long time) {}
    private record Input(BaseVehicle vehicle, Float pitch, Float roll, Float throttle, long time) {}
    private static volatile Pilot pilot;
    private static volatile Draw draw;
    private static volatile Input result;
    private static volatile boolean unavailable;
    private static Access access;
    // The PZVR input callback owns these values. The game thread sees only immutable samples.
    private static final Vector3f[] heldAt = new Vector3f[2];
    private static final Object[] heldRotation = new Object[2];
    private static final Object[] grips = new Object[2];
    private static Matrix4f modelToTracking, trackingToModel;
    private static BaseVehicle sampledVehicle;
    private static float capturedThrottle, throttleStart, pitch, roll;

    private PzvrCockpit() {}

    @LuaMethod(name="VSCReadPzvrFlightControls", global=true)
    public static KahluaTable read(BaseVehicle vehicle, boolean enabled, double throttle) {
        if (!enabled || unavailable || vehicle == null || !Double.isFinite(throttle)
            || vehicle.getScript() == null || !"Base.VSCF16Block40".equals(vehicle.getScript().getFullName())) {
            pilot = null;
            result = null;
            return null;
        }
        long now = System.nanoTime();
        pilot = new Pilot(vehicle, clamp((float)throttle, 0, 1), now);
        Input input = result;
        if (input == null || input.vehicle != vehicle || now - input.time > MAX_AGE
            || (input.pitch == null && input.throttle == null)) return null;
        KahluaTable table = LuaManager.platform.newTable();
        if (input.pitch != null) {
            table.rawset("pitch", (double)input.pitch);
            table.rawset("roll", (double)input.roll);
        }
        if (input.throttle != null) table.rawset("throttle", (double)input.throttle);
        return table;
    }

    public static void capture(Object frame, ModelSlotRenderData slot, BaseVehicle vehicle) {
        Pilot current = pilot;
        if (unavailable || current == null || current.vehicle != vehicle || slot == null) return;
        try {
            // Same Viewpoint placement convention used by PZVR's vehicle-wheel capture.
            Object models = AircraftRender.get(AircraftRender.get(frame, "scene"), "models");
            int count = ((Number)AircraftRender.get(models, "count")).intValue();
            int first = count - slot.modelData.size();
            float[] values = (float[])AircraftRender.get(models, "values");
            int[] flags = (int[])AircraftRender.get(models, "flags");
            if (first < 0 || first >= count || count > flags.length || values.length != flags.length * 68) return;
            for (int i = first; i < count; i++) {
                var instance = slot.modelData.get(i - first).modelInstance;
                if (instance != null && instance.parent == null) {
                    Matrix4f placement = new Matrix4f().set(values, i * 68);
                    if (placement.isFinite()) draw = new Draw(vehicle, placement, System.nanoTime());
                    return;
                }
            }
        } catch (RuntimeException | LinkageError e) {
            disable(e);
        }
    }

    public static void before(Object frame) {
        modelToTracking = null;
        if (unavailable) return;
        try {
            Pilot current = pilot;
            Draw captured = draw;
            long now = System.nanoTime();
            if (current == null || captured == null || captured.vehicle != current.vehicle
                || now - current.time > MAX_AGE || now - captured.time > MAX_AGE) return;
            IsoPlayer player = IsoPlayer.getInstance();
            if (player == null || player.isDead() || player.getVehicle() != current.vehicle
                || current.vehicle.getDriver() != player) return;
            if (access == null) access = new Access(frame.getClass());
            if (!(boolean)access.focused.invoke(frame)) return;
            Vector3f origin = track(captured.modelToRendered, 0, 0, 0);
            Vector3f x = track(captured.modelToRendered, 1, 0, 0);
            Vector3f y = track(captured.modelToRendered, 0, 1, 0);
            Vector3f z = track(captured.modelToRendered, 0, 0, 1);
            if (origin == null || x == null || y == null || z == null) return;
            x.sub(origin);
            y.sub(origin);
            z.sub(origin);
            Matrix4f basis = new Matrix4f(x.x,x.y,x.z,0, y.x,y.y,y.z,0, z.x,z.y,z.z,0,
                                          origin.x,origin.y,origin.z,1);
            if (!basis.isFinite() || Math.abs(basis.determinant3x3()) < 1e-5f) return;
            trackingToModel = new Matrix4f(basis).invertAffine();
            if (sampledVehicle != current.vehicle) {
                access.unregister.invoke(null, access.provider);
                clearHands();
                sampledVehicle = current.vehicle;
            }
            capturedThrottle = current.throttle;
            for (int i = 0; i < 2; i++) {
                Object hand = access.hand[i].invoke(frame);
                grips[i] = (boolean)access.tracked.invoke(hand) ? access.grip.invoke(hand) : null;
            }
            modelToTracking = basis;
            // PZVR may remove inactive providers when the XR session is reset.
            access.register.invoke(null, access.provider);
        } catch (ReflectiveOperationException | RuntimeException | LinkageError e) {
            disable(e);
        }
    }

    public static void after() {
        if (unavailable) return;
        if (modelToTracking == null) {
            clearHands();
            return;
        }
        try {
            Float throttle = null, newPitch = null, newRoll = null;
            for (int i = 0; i < 2; i++) {
                Object session = access.session.invoke(null, i);
                if (session == null || access.target.invoke(session) != access.provider || grips[i] == null) {
                    heldAt[i] = null;
                    heldRotation[i] = null;
                    continue;
                }
                Vector3f point = trackingToModel.transformPosition(position(grips[i]));
                if (heldAt[i] == null || !point.isFinite()) continue;
                if (i == RIGHT) {
                    newPitch = axis((heldAt[i].z - point.z) / .045f);
                    newRoll = axis((heldAt[i].x - point.x) / .045f);
                } else {
                    throttle = throttleTarget(throttleStart, heldAt[i], point);
                }
            }
            pitch = newPitch == null ? 0 : newPitch;
            roll = newRoll == null ? 0 : newRoll;
            result = new Input(sampledVehicle, newPitch, newRoll, throttle, System.nanoTime());
        } catch (ReflectiveOperationException | RuntimeException | LinkageError e) {
            disable(e);
        }
    }

    private static Vector3f gripCenter(int hand) {
        if (hand == LEFT) {
            return around(THROTTLE, THROTTLE_PIVOT, 1.3962634f * capturedThrottle - .6981317f);
        }
        Vector3f tilted = new Vector3f(STICK).sub(STICK_PIVOT).rotateZ(-roll * .0872665f).add(STICK_PIVOT);
        return around(tilted, STICK_PIVOT, pitch * .0872665f);
    }

    private static Vector3f around(Vector3f point, Vector3f pivot, float angle) {
        return new Vector3f(point).sub(pivot).rotateX(angle).add(pivot);
    }

    static float throttleTarget(float initial, Vector3f start, Vector3f current) {
        float startAngle = leverAngle(start), angle = leverAngle(current);
        float delta = (float)Math.atan2(Math.sin(angle - startAngle), Math.cos(angle - startAngle));
        return clamp(initial + delta / 1.3962634f, 0, 1);
    }

    private static float leverAngle(Vector3f point) {
        return (float)Math.atan2(point.z - THROTTLE_PIVOT.z, point.y - THROTTLE_PIVOT.y);
    }

    static float axis(float value) {
        float deadZone = .06f;
        return Math.copySign(clamp((Math.abs(value) - deadZone) / (1 - deadZone), 0, 1), value);
    }

    private static float clamp(float value, float low, float high) {
        return Math.max(low, Math.min(high, value));
    }

    private static void clearHands() {
        heldAt[LEFT] = heldAt[RIGHT] = null;
        heldRotation[LEFT] = heldRotation[RIGHT] = null;
        pitch = roll = 0;
        result = null;
    }

    private static void disable(Throwable error) {
        unavailable = true;
        modelToTracking = null;
        clearHands();
        AircraftRender.failure("PZVR cockpit compatibility", error);
    }

    private static Vector3f track(Matrix4f placement, float x, float y, float z) throws ReflectiveOperationException {
        Vector3f point = placement.transformPosition(x, y, z, new Vector3f());
        Object tracked = access.tracking.invoke(null, access.vec(point));
        return tracked == null ? null : access.vector(tracked);
    }

    private static Vector3f position(Object pose) throws ReflectiveOperationException {
        return access.vector(access.position.invoke(pose));
    }

    private static Object gripPose(int hand, Object rotation) throws ReflectiveOperationException {
        return access.newPose.newInstance(access.vec(modelToTracking.transformPosition(gripCenter(hand))), rotation);
    }

    private static final class Access {
        final Method focused, tracked, grip, tracking, position, rotation, x, y, z, register, unregister, session, target;
        final Method[] hand;
        final Constructor<?> newVec, newPose, contact;
        final Object provider, environment;

        Access(Class<?> frameType) throws ReflectiveOperationException {
            ClassLoader loader = frameType.getClassLoader();
            Class<?> pose = loader.loadClass("local.pzvr.Math3$Pose");
            Class<?> vec = loader.loadClass("local.pzvr.Math3$Vec");
            Class<?> role = loader.loadClass("local.pzvr.GrabSystem$Role");
            Class<?> system = loader.loadClass("local.pzvr.GrabSystem");
            Class<?> targetType = loader.loadClass("local.pzvr.GrabSystem$GrabTargetProvider");
            Class<?> behaviorType = loader.loadClass("local.pzvr.GrabSystem$GrabBehavior");
            hand = new Method[]{frameType.getMethod("left"), frameType.getMethod("right")};
            Class<?> handType = hand[LEFT].getReturnType();
            focused = frameType.getMethod("focused");
            tracked = handType.getMethod("tracked");
            grip = handType.getMethod("grip");
            tracking = loader.loadClass("local.pzvr.WorldPanels").getMethod("trackingRendered", vec);
            position = pose.getMethod("position");
            rotation = pose.getMethod("rotation");
            x = vec.getMethod("x");
            y = vec.getMethod("y");
            z = vec.getMethod("z");
            newVec = vec.getConstructor(double.class, double.class, double.class);
            newPose = pose.getConstructor(vec, rotation.getReturnType());
            contact = loader.loadClass("local.pzvr.GrabSystem$VolumeContact").getConstructor(String.class, pose, role);
            environment = role.getField("ENVIRONMENT").get(null);
            register = system.getMethod("register", targetType);
            unregister = system.getMethod("unregister", targetType);
            session = system.getMethod("session", int.class);
            target = session.getReturnType().getMethod("target");
            Object behavior = Proxy.newProxyInstance(loader, new Class<?>[]{behaviorType}, (self, method, args) -> {
                if (method.getName().equals("point")) {
                    int i = (int)args[1];
                    return modelToTracking != null && heldRotation[i] != null ? gripPose(i, heldRotation[i]) : null;
                }
                if (method.getName().equals("acquired") && args.length == 3) {
                    int i = (int)args[0];
                    Vector3f start = trackingToModel.transformPosition(PzvrCockpit.position(grips[i]));
                    if (!start.isFinite()) return null;
                    heldAt[i] = start;
                    heldRotation[i] = rotation.invoke(args[2]);
                    if (i == LEFT) throttleStart = capturedThrottle;
                }
                if (method.getName().equals("released")) {
                    int i = (int)args[0];
                    heldAt[i] = null;
                    heldRotation[i] = null;
                }
                return null;
            });
            provider = Proxy.newProxyInstance(loader, new Class<?>[]{targetType}, (self, method, args) -> switch (method.getName()) {
                case "owner" -> self;
                case "equals" -> self == args[0];
                case "hashCode" -> System.identityHashCode(self);
                case "toString" -> "Project Aces VR cockpit";
                case "behavior" -> behavior;
                case "alive" -> modelToTracking != null;
                case "eligible" -> modelToTracking != null && grips[(int)args[0]] != null;
                case "contacts" -> contacts(args[0], (int)args[1]);
                case "points" -> List.of();
                default -> false;
            });
        }

        private List<?> contacts(Object raw, int i) {
            if (raw == null || modelToTracking == null || !position.getDeclaringClass().isInstance(raw)) return List.of();
            try {
                Object snap = gripPose(i, rotation.invoke(raw));
                Vector3f point = PzvrCockpit.position(raw);
                if (!point.isFinite() || point.distanceSquared(PzvrCockpit.position(snap)) > .085f * .085f) return List.of();
                return List.of(contact.newInstance(IDS[i], snap, environment));
            } catch (ReflectiveOperationException | RuntimeException e) {
                disable(e);
                return List.of();
            }
        }

        Object vec(Vector3f point) throws ReflectiveOperationException {
            return newVec.newInstance((double)point.x, (double)point.y, (double)point.z);
        }

        Vector3f vector(Object vec) throws ReflectiveOperationException {
            return new Vector3f(((Number)x.invoke(vec)).floatValue(),
                                ((Number)y.invoke(vec)).floatValue(),
                                ((Number)z.invoke(vec)).floatValue());
        }
    }
}
