package vsc.render;

import java.util.ArrayList;
import java.util.HashMap;
import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.KahluaTable;
import se.krka.kahlua.vm.LuaClosure;
import se.krka.kahlua.vm.UpValue;
import zombie.Lua.Event;
import zombie.Lua.LuaEventManager;
import zombie.Lua.LuaManager;

/** As-is adapter for twistdwimc's 42.20 branch, which has no symbol registration API. */
public final class WhereIsMyCarSymbols {
    private static final String PUBLIC = "AcesAircraft";
    private static final String OWNED = "TTF_WIMC_TRACK_AcesAircraft";

    private WhereIsMyCarSymbols() {}

    @LuaMethod(name="VSCInstallWhereIsMyCarSymbol", global=true)
    public static boolean install(LuaClosure classifierFactory) {
        var events = new HashMap<String, Event>();
        LuaEventManager.getEvents(new ArrayList<>(), events);
        Event enter = events.get("OnEnterVehicle");
        Event exit = events.get("OnExitVehicle");
        if (enter == null || exit == null) return false;
        return install(enter.callbacks, exit.callbacks, classifierFactory);
    }

    static boolean install(Iterable<LuaClosure> enter, Iterable<LuaClosure> exit, LuaClosure factory) {
        if (factory == null) return false;
        LuaClosure exiting = callback(exit, "_addClassSymbolAtPlayer");
        LuaClosure addSymbol = closure(child(exiting, "_addClassSymbolAtPlayer"));
        LuaClosure ownedId = closure(child(addSymbol, "_ownedSymbolId"));
        KahluaTable toOwned = symbolTable(ownedId, "MPassenger", "TTF_WIMC_TRACK_MPassenger");
        KahluaTable toPublic = symbolTable(ownedId, "TTF_WIMC_TRACK_MPassenger", "MPassenger");
        if (toOwned == null || toPublic == null) return false;
        if (OWNED.equals(toOwned.rawget(PUBLIC)) && PUBLIC.equals(toPublic.rawget(OWNED))) return true;
        LuaClosure entering = callback(enter, "_classToSymbolId");
        LuaClosure init = closure(child(exiting, "_ensurePlayerInit"));
        if (init == null || init != closure(child(entering, "_ensurePlayerInit"))) return false;
        UpValue classId = child(entering, "_classToSymbolId");
        Object replacement = LuaManager.thread.call(factory, closure(classId), null, null);
        if (!(replacement instanceof LuaClosure)) return false;
        toOwned.rawset(PUBLIC, OWNED);
        toPublic.rawset(OWNED, PUBLIC);
        classId.setValue(replacement);
        return true;
    }

    private static LuaClosure callback(Iterable<LuaClosure> callbacks, String signature) {
        for (LuaClosure callback : callbacks) {
            if (child(callback, signature) != null) return callback;
        }
        return null;
    }

    private static UpValue child(LuaClosure parent, String name) {
        if (parent == null) return null;
        for (UpValue value : parent.upvalues) {
            LuaClosure function = closure(value);
            if (function != null && name.equals(function.prototype.name)) return value;
        }
        return null;
    }

    private static LuaClosure closure(UpValue value) {
        return value != null && value.getValue() instanceof LuaClosure function ? function : null;
    }

    private static KahluaTable symbolTable(LuaClosure function, String key, String expected) {
        if (function == null) return null;
        for (UpValue value : function.upvalues) {
            if (value != null && value.getValue() instanceof KahluaTable table
                && expected.equals(table.rawget(key))) return table;
        }
        return null;
    }
}
