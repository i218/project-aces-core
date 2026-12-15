package vsc.render;

import zombie.SoundManager;
import me.zed_0xff.zombie_buddy.Patch;

@Patch(className="zombie.SoundManager", methodName="updateMusic", strictMatch=true)
public final class PatchStockMenuAudio {
    @Patch.OnEnter
    public static void enter(@Patch.This SoundManager manager) {
        StockMenuAudio.stopStockTrack(manager);
    }
}
