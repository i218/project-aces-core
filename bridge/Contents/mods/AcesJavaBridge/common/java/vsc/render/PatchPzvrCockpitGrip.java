package vsc.render;

import me.zed_0xff.zombie_buddy.Patch;

@Patch(className="local.pzvr.GripCoordinator", methodName="sample", strictMatch=true)
public class PatchPzvrCockpitGrip {
    @Patch.OnEnter
    public static void before(@Patch.Argument(0) Object frame) {
        PzvrCockpit.before(frame);
    }

    @Patch.OnExit
    public static void after() {
        PzvrCockpit.after();
    }
}
