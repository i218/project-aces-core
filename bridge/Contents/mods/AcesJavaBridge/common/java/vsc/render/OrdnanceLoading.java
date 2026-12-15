package vsc.render;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.Map;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.iso.ChunkSaveWorker;
import zombie.iso.IsoCell;
import zombie.iso.IsoChunk;
import zombie.iso.IsoChunkMap;
import zombie.iso.IsoWorld;
import zombie.iso.WorldReuserThread;
import zombie.network.GameClient;
import zombie.network.GameServer;

/** A small, independently owned working set for solo ordnance collision and impact queries. */
public final class OrdnanceLoading {
    private static final int CHUNK = IsoChunkMap.CHUNK_SIZE_IN_SQUARES;
    private static final int MAX_LEASES = 64;
    private static final int MAX_PENDING = 8;
    private static final long LEASE_NS = 1_500_000_000L;
    private static final Map<Long, Lease> leases = new LinkedHashMap<>();
    private static IsoCell cell;
    private static IsoChunkMap owner;
    private static boolean failed;

    private OrdnanceLoading() {}

    private static final class Lease {
        final int x, y;
        final IsoChunk chunk;
        long until;
        boolean ready;

        Lease(int x, int y, IsoChunk chunk, long until) {
            this.x = x;
            this.y = y;
            this.chunk = chunk;
            this.until = until;
        }
    }

    private static IsoCell current() {
        return IsoWorld.instance == null ? null : IsoWorld.instance.currentCell;
    }

    private static long key(int x, int y) {
        return ((long)x << 32) | (y & 0xffffffffL);
    }

    private static int nativeKey(int x, int y) {
        return (x << 16) + y;
    }

    private static boolean valid(double x, double y) {
        return Double.isFinite(x) && Double.isFinite(y) && Math.abs(x) < 10_000_000 && Math.abs(y) < 10_000_000;
    }

    @LuaMethod(name="VSCOrdnanceChunk", global=true)
    public static IsoChunk chunk(double x, double y, boolean request) {
        if (GameClient.client || GameServer.server || !valid(x, y) || failed) return null;
        IsoCell current = current();
        if (current == null) return null;
        int tileX = (int)Math.floor(x), tileY = (int)Math.floor(y);
        int wx = Math.floorDiv(tileX, CHUNK), wy = Math.floorDiv(tileY, CHUNK);
        IsoChunkMap.bSettingChunk.lock();
        try {
            if (current != cell) {
                if (!request) return null;
                clear();
                cell = current;
            }
            long key = key(wx, wy), now = System.nanoTime();
            Lease existing = leases.get(key);
            if (existing != null) {
                if (request) existing.until = now + LEASE_NS;
                return existing.chunk.loaded && !existing.ready ? existing.chunk : null;
            }
            if (!request || !IsoWorld.instance.getMetaGrid().isValidChunk(wx, wy)) return null;
            IsoChunk normal = current.getChunkForGridSquare(tileX, tileY, 0);
            if (normal != null && normal.loaded) return normal;
            if (leases.size() >= MAX_LEASES || pending() >= MAX_PENDING) return null;
            if (owner == null) {
                owner = new IsoChunkMap(cell);
                owner.ignore = true;
            }
            IsoChunk nativeChunk = IsoChunkMap.SharedChunks.get(nativeKey(wx, wy));
            if (nativeChunk == null) nativeChunk = owner.LoadChunkForLater(wx, wy, 0, 0);
            else if (!nativeChunk.refs.contains(owner)) nativeChunk.refs.add(owner);
            if (nativeChunk == null) return null;
            Lease lease = new Lease(wx, wy, nativeChunk, now + LEASE_NS);
            if (!nativeChunk.loaded) lease.ready = AircraftRayLoading.takeCold(nativeChunk);
            leases.put(key, lease);
            return nativeChunk.loaded ? nativeChunk : null;
        } catch (RuntimeException ex) {
            disable(ex);
            return null;
        } finally {
            IsoChunkMap.bSettingChunk.unlock();
        }
    }

    private static int pending() {
        int pending = 0;
        for (Lease lease : leases.values()) if (!lease.chunk.loaded) pending++;
        return pending;
    }

    // Vanilla has completed I/O but has no player window to receive this chunk.
    public static boolean completed(IsoChunk chunk) {
        IsoChunkMap.bSettingChunk.lock();
        try {
            Lease lease = leases.get(key(chunk.wx, chunk.wy));
            if (lease == null || lease.chunk != chunk || chunk.loaded) return false;
            lease.ready = true;
            return true;
        } finally {
            IsoChunkMap.bSettingChunk.unlock();
        }
    }

    public static void update() {
        if (cell == null || failed) return;
        IsoChunkMap.bSettingChunk.lock();
        try {
            if (cell != current() || GameClient.client || GameServer.server) {
                clear();
                return;
            }
            long now = System.nanoTime();
            int activations = 2;
            for (var entry : new ArrayList<>(leases.entrySet())) {
                Lease lease = entry.getValue();
                if (now >= lease.until && !lease.ready) release(entry.getKey(), lease);
                else if (lease.ready && activations > 0 && activate(lease)) activations--;
            }
        } catch (RuntimeException ex) {
            disable(ex);
        } finally {
            IsoChunkMap.bSettingChunk.unlock();
        }
    }

    private static boolean activate(Lease lease) {
        IsoChunk chunk = lease.chunk;
        if (chunk.loaded) {
            lease.ready = false;
            return false;
        }
        // If a player arrived in the meantime, let the ordinary update attach and activate it.
        for (IsoChunkMap map : cell.chunkMap) {
            if (map != null && !map.ignore && chunk.refs.contains(map)) {
                if (IsoChunk.loadGridSquare.contains(chunk) || IsoChunk.loadGridSquare.size() < 32 && IsoChunk.loadGridSquare.add(chunk)) {
                    lease.ready = false;
                    return true;
                }
                return false;
            }
        }
        owner.worldX = lease.x;
        owner.worldY = lease.y;
        if (!owner.setChunkDirect(chunk, false)) return false;
        // The same two main-thread operations the native completion path performs.
        chunk.doLoadGridsquare();
        lease.ready = false;
        return true;
    }

    private static void release(long key, Lease lease) {
        leases.remove(key);
        IsoChunk chunk = lease.chunk;
        chunk.refs.remove(owner);
        if (!chunk.refs.isEmpty()) {
            if (lease.ready && !chunk.loaded) AircraftRayLoading.returnCold(chunk);
            return;
        }
        IsoChunkMap.SharedChunks.remove(nativeKey(lease.x, lease.y), chunk);
        if (chunk.loaded) {
            chunk.removeFromWorld();
            ChunkSaveWorker.instance.Add(chunk);
        } else if (lease.ready) {
            WorldReuserThread.instance.addReuseChunk(chunk);
        }
    }

    private static void disable(RuntimeException ex) {
        failed = true;
        AircraftRender.failure("solo ordnance streaming disabled", ex);
        try { clear(); } catch (RuntimeException cleanup) { ex.addSuppressed(cleanup); }
    }

    public static void worldClosed() {
        clear();
        failed = false;
    }

    static void clear() {
        IsoChunkMap.bSettingChunk.lock();
        try {
            for (var entry : new ArrayList<>(leases.entrySet())) release(entry.getKey(), entry.getValue());
            owner = null;
            cell = null;
        } finally {
            IsoChunkMap.bSettingChunk.unlock();
        }
    }
}
