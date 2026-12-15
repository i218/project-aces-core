package vsc.render;

import me.zed_0xff.zombie_buddy.Patch;

@Patch(className="zombie.commands.CommandBase",methodName="findCommandCls",strictMatch=true)
public final class PatchAcesSpawnCommand {
    @Patch.OnExit
    public static void exit(@Patch.Argument(0) String command, @Patch.Return(readOnly=false) Class<?> result) {
        if (result != null || command == null) return;
        String text = command.strip();
        int end = 0;
        while (end < text.length() && !Character.isWhitespace(text.charAt(end))) end++;
        if (text.substring(0,end).equalsIgnoreCase("acesspawn")) result = AcesSpawnCommand.class;
    }
}
