package vsc.render;

import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.DriverManager;
import java.util.Base64;
import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.ZomboidFileSystem;
import zombie.core.logger.ExceptionLogger;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoObject;
import zombie.iso.IsoWorld;
import zombie.network.GameClient;
import zombie.scripting.ScriptManager;
import zombie.vehicles.BaseVehicle;
import zombie.vehicles.VehiclesDB2;
import zombie.world.moddata.GlobalModData;

/** Full stock vehicle save format for server-owned transport. Lua owns the transaction. */
public final class VehicleTransport {
    private static final int MAX_BYTES = 16 * 1024 * 1024;
    private static final int SEGMENT = 8192;
    private VehicleTransport() {}

    @LuaMethod(name="VSCCheckpointVehicleCargo",global=true)
    public static boolean checkpointCargo() {
        if (GameClient.client) return false;
        try {
            GlobalModData.instance.save();
            return true;
        } catch (java.io.IOException ex) {
            ExceptionLogger.logException(ex);
            return false;
        }
    }

    @LuaMethod(name="VSCCaptureVehicleTransport", global=true)
    public static KahluaTable capture(BaseVehicle vehicle) {
        if (GameClient.client || vehicle == null || vehicle.getCurrentSquare() == null) return null;
        try {
            var bytes = ByteBuffer.allocate(MAX_BYTES);
            vehicle.save(bytes, false);
            String encoded = Base64.getEncoder().encodeToString(
                java.util.Arrays.copyOf(bytes.array(), bytes.position()));
            KahluaTable snapshot = LuaManager.platform.newTable();
            snapshot.rawset("version", (double) IsoWorld.getWorldVersion());
            float height = vehicle.jniTransform.origin.y
                - vehicle.getCurrentSquare().getZ() * BaseVehicle.PHYSICS_Z_SCALE * 3f;
            snapshot.rawset("height", (double) height);
            for (int i = 0; i < encoded.length(); i += SEGMENT)
                snapshot.rawset(1 + i / SEGMENT, encoded.substring(i, Math.min(i + SEGMENT, encoded.length())));
            return snapshot;
        } catch (Exception ex) {
            ExceptionLogger.logException(ex);
            return null;
        }
    }

    @LuaMethod(name="VSCSpawnVehicleTransport", global=true)
    public static BaseVehicle spawn(KahluaTable snapshot, String script, IsoGridSquare square, double heading) {
        return spawnStaged(snapshot,script,square,heading,null,null);
    }

    @LuaMethod(name="VSCSpawnVehicleTransportStaged", global=true)
    public static BaseVehicle spawnStaged(KahluaTable snapshot, String script, IsoGridSquare square, double heading,
                                          String marker, String stage) {
        if (GameClient.client || snapshot == null || square == null || !square.TreatAsSolidFloor()
                || !Double.isFinite(heading) || ScriptManager.instance.getVehicle(script) == null) return null;
        BaseVehicle vehicle = null;
        boolean published = false;
        try {
            vehicle = decode(snapshot,square);
            if (vehicle == null || !script.equals(vehicle.getScriptName())) return null;
            vehicle.setScript(script);
            if (!sameStoredParts(decode(snapshot,square),vehicle)) {
                throw new java.io.IOException("decoded vehicle parts or ignition failed transport verification");
            }
            vehicle.setPreviouslyEntered(true);
            int level = square.getZ();
            vehicle.setX(square.getX() + .5f);
            vehicle.setY(square.getY() + .5f);
            vehicle.setZ(level);
            float height = ((Number) snapshot.rawget("height")).floatValue();
            if (!Float.isFinite(height)) throw new java.io.IOException("invalid saved transport height");
            vehicle.savedPhysicsZ = level * BaseVehicle.PHYSICS_Z_SCALE * 3f + height;
            vehicle.savedRot.rotationY((float) Math.toRadians(heading));
            vehicle.jniTransform.setRotation(vehicle.savedRot);
            vehicle.chunk = square.getChunk();
            vehicle.setCurrentSquare(square);
            if (marker != null) vehicle.getModData().rawset(marker,stage);
            VehiclesDB2.instance.setVehicleLoaded(vehicle);
            VehiclesDB2.instance.setVehicleUnloaded(vehicle);
            vehicle.chunk.vehicles.add(vehicle);
            published = true;
            // createPhysics consumes savedPhysicsZ and resets it to NaN.
            vehicle.addToWorld();
            vehicle.setZ(level);
            vehicle.setCurrentSquare(square);
            return vehicle;
        } catch (Exception ex) {
            if (published && vehicle != null) vehicle.permanentlyRemove();
            ExceptionLogger.logException(ex);
            return null;
        }
    }

    private static BaseVehicle decode(KahluaTable snapshot, IsoGridSquare square) throws java.io.IOException {
        StringBuilder encoded = new StringBuilder();
        for (int i = 1; snapshot.rawget(i) instanceof String segment; i++) {
            if (segment.length() > SEGMENT || encoded.length() > (MAX_BYTES * 4 / 3 + 4)) return null;
            encoded.append(segment);
        }
        return decode(Base64.getDecoder().decode(encoded.toString()),
            ((Number) snapshot.rawget("version")).intValue(),square);
    }

    private static BaseVehicle decode(byte[] payload,int version,IsoGridSquare square) throws java.io.IOException {
        if (payload.length == 0 || payload.length > MAX_BYTES) return null;
        var bytes = ByteBuffer.wrap(payload);
        if (!(IsoObject.factoryFromFileInput(square.getCell(), bytes) instanceof BaseVehicle vehicle)) return null;
        vehicle.load(bytes,version,false);
        return bytes.hasRemaining() ? null : vehicle;
    }

    /** Existing transport mods can verify their stock payload before publishing a replacement. */
    @LuaMethod(name="VSCVerifyVehicleTransportPayload",global=true)
    public static boolean verifyPayload(byte[] payload, int version, IsoGridSquare square, BaseVehicle actual) {
        if (GameClient.client || payload==null || square==null || actual==null) return false;
        try {
            return sameStoredParts(decode(payload,version,square),actual);
        } catch (Exception ex) {
            ExceptionLogger.logException(ex);
            return false;
        }
    }

    private static boolean sameStoredParts(BaseVehicle expected,BaseVehicle actual) throws java.io.IOException {
        if (expected==null || !expected.getScriptName().equals(actual.getScriptName())) return false;
        expected.setScript(expected.getScriptName());
        if (expected.getPartCount()!=actual.getPartCount()) return false;
        var left=ByteBuffer.allocate(MAX_BYTES);
        var right=ByteBuffer.allocate(MAX_BYTES);
        if (expected.getCurrentKey()!=null) expected.getCurrentKey().saveWithSize(left,false);
        if (actual.getCurrentKey()!=null) actual.getCurrentKey().saveWithSize(right,false);
        if (!left.flip().equals(right.flip())) return false;
        for (int i=0;i<expected.getPartCount();i++) {
            var part=expected.getPartByIndex(i);
            var restored=actual.getPartById(part.getId());
            if (restored==null) return false;
            left.clear();right.clear();
            part.save(left);
            restored.save(right);
            if (!left.flip().equals(right.flip())) return false;
        }
        return true;
    }

    @LuaMethod(name="VSCSaveVehicleTransport",global=true)
    public static int save(BaseVehicle vehicle) {
        if (GameClient.client || vehicle==null || !VehiclesDB2.instance.isVehicleLoaded(vehicle)) return -1;
        VehiclesDB2.instance.updateVehicle(vehicle);
        return vehicle.getSqlId();
    }

    @LuaMethod(name="VSCVehicleTransportSaved",global=true)
    public static boolean saved(int id, String receipt) {
        return "marked".equals(record(id,receipt));
    }

    @LuaMethod(name="VSCVehicleTransportRecord",global=true)
    public static String record(int id, String receipt) {
        if (GameClient.client || id < 1 || (receipt!=null && receipt.length()!=36)) return "unknown";
        var path=Path.of(ZomboidFileSystem.instance.getCurrentSaveDir()).toAbsolutePath().resolve("vehicles.db");
        if (!Files.isRegularFile(path)) return "unknown";
        try (var connection=DriverManager.getConnection("jdbc:sqlite:"+path.toUri()+"?mode=ro");
             var query=connection.prepareStatement("SELECT instr(data,?),instr(data,?) FROM vehicles WHERE id=?")) {
            query.setQueryTimeout(1);
            query.setBytes(1,receipt==null ? null : receipt.getBytes(StandardCharsets.UTF_8));
            query.setBytes(2,receipt==null ? null : ("pending."+receipt).getBytes(StandardCharsets.UTF_8));
            query.setInt(3,id);
            try (var rows=query.executeQuery()) {
                if (!rows.next()) return "missing";
                if (rows.getInt(2)>0) return "partial";
                if (rows.getInt(1)>0) return "marked";
                return "present";
            }
        } catch (java.sql.SQLException ex) {
            return "unknown";
        }
    }

    @LuaMethod(name="VSCFindVehicleTransportRecord",global=true)
    public static String findRecord(String receipt) {
        if (GameClient.client || receipt==null || receipt.length()!=36) return "unknown";
        var path=Path.of(ZomboidFileSystem.instance.getCurrentSaveDir()).toAbsolutePath().resolve("vehicles.db");
        if (!Files.isRegularFile(path)) return "unknown";
        try (var connection=DriverManager.getConnection("jdbc:sqlite:"+path.toUri()+"?mode=ro");
             var query=connection.prepareStatement("SELECT instr(data,?) FROM vehicles WHERE instr(data,?)>0 LIMIT 1")) {
            query.setQueryTimeout(1);
            query.setBytes(1,("pending."+receipt).getBytes(StandardCharsets.UTF_8));
            query.setBytes(2,receipt.getBytes(StandardCharsets.UTF_8));
            try (var rows=query.executeQuery()) {
                if (!rows.next()) return "missing";
                return rows.getInt(1)>0 ? "partial" : "marked";
            }
        } catch (java.sql.SQLException ex) {
            return "unknown";
        }
    }
}
