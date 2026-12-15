package vsc.render;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.network.ServerMap;

@Patch(className="zombie.network.ServerMap", methodName="postupdate", strictMatch=true)
public class PatchServerBombLoading {
    @Patch.OnEnter public static void enter(@Patch.This ServerMap map) {
        ServerBombLoading.maintain(map);
    }
}
