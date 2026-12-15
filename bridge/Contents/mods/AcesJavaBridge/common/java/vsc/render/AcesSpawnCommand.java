package vsc.render;

import se.krka.kahlua.integration.LuaReturn;
import zombie.Lua.LuaManager;
import zombie.characters.Capability;
import zombie.characters.Role;
import zombie.commands.AltCommandArgs;
import zombie.commands.CommandArgs;
import zombie.commands.CommandHelp;
import zombie.commands.CommandName;
import zombie.commands.RequiredCapability;
import zombie.commands.serverCommands.AddVehicleCommand;
import zombie.core.raknet.UdpConnection;

/** The same permission and native placement rules as the stock addvehicle command. */
@CommandName(name="acesspawn")
@CommandHelp(helpText="UI_VSC_AcesSpawnHelp")
@RequiredCapability(requiredCapability=Capability.ManipulateVehicle)
@AltCommandArgs({
    @CommandArgs(required={"([a-zA-Z0-9_.-]+)"},argName=AddVehicleCommand.scriptOnly),
    @CommandArgs(required={"([a-zA-Z0-9_.-]+)","(-?\\d+),(-?\\d+),(-?\\d+)"},argName=AddVehicleCommand.scriptCoordinate),
    @CommandArgs(required={"([a-zA-Z0-9_.-]+)","(.+)"},argName=AddVehicleCommand.scriptPlayer)
})
public final class AcesSpawnCommand extends AddVehicleCommand {
    public AcesSpawnCommand(String username, Role role, String command, UdpConnection connection) {
        super(username, role, command, connection);
    }

    @Override
    protected String Command() {
        String script = getCommandArg(0);
        boolean list = "list".equalsIgnoreCase(script) && getCommandArgsCount() == 1;
        Object function = LuaManager.getFunctionObject(list ? "VSC.VehicleSpawn.list" : "VSC.VehicleSpawn.registered");
        if (function == null) return "Project Aces vehicle registry is not ready.";
        LuaReturn result = list
            ? LuaManager.caller.protectedCall(LuaManager.thread, function)
            : LuaManager.caller.protectedCall(LuaManager.thread, function, script);
        if (!result.isSuccess()) return "Project Aces vehicle registry lookup failed.";
        if (list) return String.valueOf(result.getFirst());
        if (!Boolean.TRUE.equals(result.getFirst())) return "Unknown Project Aces vehicle. Use acesspawn list.";
        return super.Command();
    }
}
