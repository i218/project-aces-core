package vsc.render;

import java.util.ArrayList;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.Map;
import java.util.Set;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.characters.IsoPlayer;
import zombie.core.raknet.UdpConnection;
import zombie.iso.IsoMetaGrid;
import zombie.iso.IsoWorld;
import zombie.network.GameServer;
import zombie.network.ServerMap;
import zombie.vehicles.BaseVehicle;

/** Plans from the server's replicated aircraft state and connected pilot slots. */
public final class ServerAircraftRayLoading {
    private static final long SAMPLE_NS = 100_000_000L;
    private static final int HISTORY_CHUNKS = RayLoadingPlan.MAX * 3;
    // Server cells are larger than client chunks. Share the native intake with ordnance.
    private static final int MAX_CELLS = 24;
    private static final Map<IsoPlayer, Flight> flights = new LinkedHashMap<>();
    private static boolean enabled;
    private static ServerMap owner;

    private ServerAircraftRayLoading() {}

    private static final class Flight {
        final UdpConnection connection;
        final BaseVehicle vehicle;
        RayLoadingPlan plan = new RayLoadingPlan();
        final ServerAircraftPrediction prediction = new ServerAircraftPrediction();
        final Set<Long> cells = new LinkedHashSet<>();
        long nextSample;

        Flight(UdpConnection connection, BaseVehicle vehicle) {
            this.connection = connection;
            this.vehicle = vehicle;
        }

        void sample(ServerMap map, IsoMetaGrid grid, IsoPlayer pilot, long now) {
            var velocity = vehicle.jniLinearVelocity;
            boolean authorized = vehicle.getNetPlayerId() == pilot.getOnlineID()
                && vehicle.hasAuthorization(connection) && !AircraftStreamingMotion.waitingForChunks(vehicle);
            var forecast = prediction.sample(vehicle.networkUpdateTime, now, vehicle.getX(), vehicle.getY(),
                velocity.x, velocity.z, authorized);
            if (forecast == null || forecast.reset()) {
                plan = new RayLoadingPlan();
                cells.clear();
                nextSample = 0;
            }
            if (forecast == null) return;
            if (nextSample != 0 && now - nextSample < 0) return;
            nextSample = now + SAMPLE_NS;
            // Keep room for maneuver history even when the current cone fills its own chunk budget.
            plan.update(forecast.x(), forecast.y(), forecast.vx(), forecast.vy(),
                RayLoadingPlan.MAX, HISTORY_CHUNKS, forecast.leadTiles());
            cells.clear();
            for (long chunk : plan.keys()) {
                int x = RayLoadingPlan.x(chunk), y = RayLoadingPlan.y(chunk);
                if (!grid.isValidChunk(x, y)) continue;
                int cellX = map.worldSquareToServerCellXY(x * RayLoadingPlan.CHUNK);
                int cellY = map.worldSquareToServerCellXY(y * RayLoadingPlan.CHUNK);
                cells.add(RayLoadingPlan.key(cellX, cellY));
            }
        }
    }

    @LuaMethod(name="VSCSetServerAircraftRayLoading", global=true)
    public static void setEnabled(boolean value) {
        if (!GameServer.server) return;
        enabled = value;
        if (!value) flights.clear();
    }

    private static BaseVehicle aircraft(IsoPlayer pilot) {
        if (pilot == null || pilot.isDead()) return null;
        BaseVehicle vehicle = pilot.getVehicle();
        return AircraftSpeed.registered(vehicle) && !vehicle.isRemovedFromWorld()
            && vehicle.getDriver() == pilot ? vehicle : null;
    }

    static void append(ServerMap map, Set<Long> wanted, int limit) {
        if (owner != map) {
            owner = map;
            flights.clear();
        }
        IsoMetaGrid grid = IsoWorld.instance == null ? null : IsoWorld.instance.getMetaGrid();
        if (!enabled || grid == null || GameServer.udpEngine == null) {
            flights.clear();
            return;
        }

        long now = System.nanoTime();
        var active = new LinkedHashSet<IsoPlayer>();
        for (var connection : GameServer.udpEngine.connections) {
            if (!connection.isFullyConnected()) continue;
            for (IsoPlayer pilot : connection.players) {
                BaseVehicle vehicle = aircraft(pilot);
                if (vehicle == null || !active.add(pilot)) continue;
                Flight flight = flights.get(pilot);
                if (flight == null || flight.connection != connection || flight.vehicle != vehicle) {
                    flight = new Flight(connection, vehicle);
                    flights.put(pilot, flight);
                }
                flight.sample(map, grid, pilot, now);
            }
        }
        // Reconcile pilot ownership every server tick, even between geometry samples.
        flights.keySet().retainAll(active);

        int target = Math.min(limit, wanted.size() + MAX_CELLS);
        var pending = new ArrayList<Iterator<Long>>(flights.size());
        for (Flight flight : flights.values()) pending.add(flight.cells.iterator());
        while (wanted.size() < target && !pending.isEmpty()) {
            for (var iterator = pending.iterator(); iterator.hasNext() && wanted.size() < target;) {
                var cells = iterator.next();
                while (cells.hasNext() && !wanted.add(cells.next())) {
                    // Already covered by ordnance or another aircraft.
                }
                if (!cells.hasNext()) iterator.remove();
            }
        }
    }
}
