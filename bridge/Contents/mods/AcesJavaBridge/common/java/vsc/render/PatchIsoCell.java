package vsc.render;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.IsoCell;
@Patch(className="zombie.iso.IsoCell",methodName="render")
public class PatchIsoCell {
 @Patch.OnEnter public static void enter(){AircraftRender.beginIso();if(!zombie.core.PerformanceSettings.fboRenderChunk)try{AircraftIsoTerrain.queue();}catch(Throwable t){AircraftRender.failure("Java isometric terrain capture",t);}}
 @Patch.OnExit public static void exit(@Patch.This IsoCell cell){try{AircraftRender.finishIso(cell);}catch(Throwable t){AircraftRender.failure("isometric draw",t);}}
}
