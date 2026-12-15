package vsc.render;

import me.zed_0xff.zombie_buddy.Patch;
import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.Event;
import zombie.characters.IsoPlayer;
import zombie.core.Translator;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.vehicles.VehicleManager;
import zombie.vehicles.BaseVehicle;

/** Keep aircraft out of W900's road-vehicle serializer, including on a dedicated server. */
@Patch(className="zombie.Lua.Event",methodName="trigger",strictMatch=true)
public final class PatchAircraftW900Loading {
    public static BaseVehicle resolve(Object rawId) {
        if (!(rawId instanceof Number id) || VehicleManager.instance == null) return null;
        double value=id.doubleValue();
        return value==(short)value ? VehicleManager.instance.getVehicleByID((short)value) : null;
    }

    @Patch.OnEnter(skipOn=true)
    public static boolean enter(@Patch.This Event event,@Patch.Argument(2) Object[] args) {
        if (!"OnClientCommand".equals(event.name) || (GameClient.client && !GameServer.server)
                || args == null || args.length != 4 || !"msw".equals(args[0]) || !"loadVehicle".equals(args[1])
                || !(args[3] instanceof KahluaTable request)) return false;
        BaseVehicle trailer=resolve(request.rawget("trailer"));
        if (trailer==null || !"Base.SemiTrailerCartrailer".equals(trailer.getScriptName())
                || !AircraftSpeed.registered(resolve(request.rawget("vehicle")))) return false;
        if (args[2] instanceof IsoPlayer player) {
            String message = Translator.getText("UI_VSC_W900AircraftBlocked");
            if (GameServer.server) player.transmitHaloNote(message);
            else player.setHaloNote(message);
        }
        return true;
    }
}
