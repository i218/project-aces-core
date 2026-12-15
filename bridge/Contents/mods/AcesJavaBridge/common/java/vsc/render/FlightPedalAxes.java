package vsc.render;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import org.lwjgl.glfw.GLFW;
import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;

public final class FlightPedalAxes {
    private static final long FRESH_NS = 500_000_000L;
    private record Device(String guid, String name, float[] axes, byte[] buttons) {}
    private record Sample(long time, List<Device> devices) {}
    private static volatile long requested;
    private static volatile Sample sample;

    private FlightPedalAxes() {}

    // Called after the engine polls controllers on the GLFW thread.
    public static void poll() {
        long now = System.nanoTime();
        if (requested == 0 || now - requested > FRESH_NS) return;
        try {
            sample = new Sample(now, collect());
        } catch (RuntimeException | LinkageError failure) {
            sample = null;
            AircraftRender.failure("flight controller input", failure);
        }
    }

    private static List<Device> collect() {
        var devices = new ArrayList<Device>();
        var seen = new HashSet<String>();
        var ambiguous = new HashSet<String>();
        for (int id = GLFW.GLFW_JOYSTICK_1; id <= GLFW.GLFW_JOYSTICK_LAST; id++) {
            if (!GLFW.glfwJoystickPresent(id)) continue;
            String guid = GLFW.glfwGetJoystickGUID(id);
            var raw = GLFW.glfwGetJoystickAxes(id);
            if (guid == null || raw == null || !raw.hasRemaining()) continue;
            if (!seen.add(guid)) ambiguous.add(guid);
            float[] axes = new float[raw.remaining()];
            raw.get(axes);
            var rawButtons = GLFW.glfwGetJoystickButtons(id);
            byte[] buttons = new byte[rawButtons == null ? 0 : rawButtons.remaining()];
            if (rawButtons != null) rawButtons.get(buttons);
            devices.add(new Device(guid, GLFW.glfwGetJoystickName(id), axes, buttons));
        }
        devices.removeIf(d -> ambiguous.contains(d.guid));
        return devices;
    }

    @LuaMethod(name="VSCReadFlightPedalAxes", global=true)
    public static KahluaTable read() {
        long now = System.nanoTime();
        requested = now;
        Sample current = sample;
        if (current == null || now - current.time > FRESH_NS) return null;
        KahluaTable result = LuaManager.platform.newTable();
        for (Device device : current.devices) {
            KahluaTable axes = LuaManager.platform.newTable();
            if (device.name != null) axes.rawset("name", device.name);
            for (int i = 0; i < device.axes.length; i++) {
                if (Float.isFinite(device.axes[i])) axes.rawset((double)(i + 1), (double)device.axes[i]);
            }
            KahluaTable buttons = LuaManager.platform.newTable();
            for (int i = 0; i < device.buttons.length; i++) {
                if (device.buttons[i] == GLFW.GLFW_PRESS) buttons.rawset((double)(i + 1), true);
            }
            axes.rawset("buttons", buttons);
            result.rawset(device.guid, axes);
        }
        return result;
    }
}
