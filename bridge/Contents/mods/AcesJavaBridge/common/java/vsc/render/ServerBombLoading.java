package vsc.render;

import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.Map;
import java.util.Set;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.network.GameServer;
import zombie.network.ServerMap;

/** Short, server-owned references refreshed immediately before native cell eviction. */
public final class ServerBombLoading {
    private static final int CELL_SIZE = 64;
    private static final int MAX_LEASES = 128;
    private static final int MAX_CELLS = 64;
    private static final int NEW_PER_TICK = 4;
    private static final double MAX_SWEEP = 256;
    private static final long ABANDONED_NS = 3_000_000_000L;
    private static final Map<Integer, Lease> leases = new LinkedHashMap<>();
    private static final Set<Long> admitted = new LinkedHashSet<>();
    private static ServerMap owner;

    private ServerBombLoading() {}

    private record Shape(double x, double y, double a, double b, boolean impact) {}
    private record Lease(Shape shape, Set<Long> cells, long deadline) {}

    private static boolean valid(double value) {
        return Double.isFinite(value) && Math.abs(value) < 10_000_000;
    }

    private static ServerMap current() {
        ServerMap map = GameServer.server ? ServerMap.instance : null;
        if (owner != map) {
            owner = map;
            leases.clear();
            admitted.clear();
        }
        return map;
    }

    @LuaMethod(name="VSCServerBombCorridor", global=true)
    public static void corridor(int id, double x, double y, double toX, double toY) {
        if (!valid(toX) || !valid(toY) || Math.hypot(toX - x, toY - y) > MAX_SWEEP) return;
        submit(id, new Shape(x, y, toX, toY, false));
    }

    @LuaMethod(name="VSCServerBombImpactArea", global=true)
    public static void impactArea(int id, double x, double y, double radius) {
        if (!Double.isFinite(radius) || radius <= 0 || radius > 32) return;
        submit(id, new Shape(x, y, radius, 0, true));
    }

    @LuaMethod(name="VSCReleaseServerBombArea", global=true)
    public static void release(int id) {
        if (current() != null) leases.remove(id);
    }

    @LuaMethod(name="VSCServerBombVisible", global=true)
    public static boolean visible(double x, double y) {
        if (!GameServer.server || !valid(x) || !valid(y) || GameServer.udpEngine == null) return false;
        for (var connection : GameServer.udpEngine.connections) {
            if (connection.isFullyConnected() && connection.isRelevantTo((float)x, (float)y)) return true;
        }
        return false;
    }

    private static void submit(int id, Shape shape) {
        ServerMap map = current();
        if (map == null || id <= 0 || !valid(shape.x) || !valid(shape.y)) return;
        Lease old = leases.get(id);
        if (old == null && leases.size() >= MAX_LEASES) return;
        Set<Long> cells = old != null && old.shape.equals(shape) ? old.cells : cells(map, shape);
        leases.put(id, new Lease(shape, cells, System.nanoTime() + ABANDONED_NS));
    }

    private static int cell(ServerMap map, double value) {
        return map.worldSquareToServerCellXY((int)Math.floor(value));
    }

    private static Set<Long> cells(ServerMap map, Shape s) {
        var result = new LinkedHashSet<Long>();
        int startX = cell(map, s.x), startY = cell(map, s.y);
        result.add(RayLoadingPlan.key(startX, startY));
        double minX = s.impact ? s.x - s.a : Math.min(s.x, s.a);
        double minY = s.impact ? s.y - s.a : Math.min(s.y, s.b);
        double maxX = s.impact ? s.x + s.a : Math.max(s.x, s.a);
        double maxY = s.impact ? s.y + s.a : Math.max(s.y, s.b);
        for (int y = cell(map, minY); y <= cell(map, maxY); y++) {
            for (int x = cell(map, minX); x <= cell(map, maxX); x++) {
                double left = x * (double)CELL_SIZE, top = y * (double)CELL_SIZE;
                if (s.impact ? circle(s, left, top) : segment(s, left, top)) {
                    result.add(RayLoadingPlan.key(x, y));
                }
            }
        }
        return result;
    }

    private static boolean circle(Shape s, double left, double top) {
        double dx = Math.max(left - s.x, Math.max(0, s.x - (left + CELL_SIZE)));
        double dy = Math.max(top - s.y, Math.max(0, s.y - (top + CELL_SIZE)));
        return dx * dx + dy * dy <= s.a * s.a;
    }

    private static boolean segment(Shape s, double left, double top) {
        double enter = 0, exit = 1;
        double dx = s.a - s.x, dy = s.b - s.y;
        if (dx != 0) {
            double a = (left - s.x) / dx, b = (left + CELL_SIZE - s.x) / dx;
            enter = Math.max(enter, Math.min(a, b));
            exit = Math.min(exit, Math.max(a, b));
        }
        if (dy != 0) {
            double a = (top - s.y) / dy, b = (top + CELL_SIZE - s.y) / dy;
            enter = Math.max(enter, Math.min(a, b));
            exit = Math.min(exit, Math.max(a, b));
        }
        return enter <= exit;
    }

    public static void maintain(ServerMap map) {
        if (map != current()) return;
        long now = System.nanoTime();
        leases.values().removeIf(lease -> lease.deadline <= now);
        var wanted = new LinkedHashSet<Long>();
        for (Lease lease : leases.values()) if (lease.shape.impact) wanted.addAll(lease.cells);
        // Retain the current cell of each bomb before spending budget on lookahead.
        for (Lease lease : leases.values()) if (!lease.shape.impact) wanted.add(lease.cells.iterator().next());
        for (Lease lease : leases.values()) if (!lease.shape.impact) wanted.addAll(lease.cells);
        ServerAircraftRayLoading.append(map, wanted, MAX_CELLS);
        Iterator<Long> trim = wanted.iterator();
        for (int i = 0; trim.hasNext(); i++) {
            trim.next();
            if (i >= MAX_CELLS) trim.remove();
        }
        admitted.retainAll(wanted);
        int remaining = NEW_PER_TICK;
        for (long key : wanted) {
            if (!admitted.contains(key)) {
                if (remaining == 0) continue;
                admitted.add(key);
                remaining--;
            }
            map.importantAreaIn(RayLoadingPlan.x(key), RayLoadingPlan.y(key));
        }
    }
}
