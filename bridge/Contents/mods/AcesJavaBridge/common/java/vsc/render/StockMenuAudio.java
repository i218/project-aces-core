package vsc.render;

import fmod.fmod.FMODSoundEmitter;
import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.KahluaTable;
import zombie.GameSounds;
import zombie.GameWindow;
import zombie.Lua.LuaManager;
import zombie.SoundManager;
import zombie.audio.GameSound;
import zombie.gameStates.MainScreenState;

public final class StockMenuAudio {
    private static volatile KahluaTable owner;
    private static volatile KahluaTable musicAddon;

    private StockMenuAudio() {}

    @LuaMethod(name="VSCSetStockMenuAudioMuted", global=true)
    public static void setMuted(boolean muted) {
        owner = muted ? LuaManager.env : null;
    }

    @LuaMethod(name="VSCSetMenuMusicAddonActive", global=true)
    public static void setMusicAddonActive(boolean active) {
        musicAddon = active ? LuaManager.env : null;
    }

    @LuaMethod(name="VSCIsStockMenuMusic", global=true)
    public static boolean isStockMusic() {
        return isStock(GameSounds.getSound("MusicCombined"));
    }

    static boolean isStock(GameSound sound) {
        if (sound == null || sound.clips.size() != 1) return false;
        var clip = sound.clips.get(0);
        return nativeEvent(clip, "Music/Main");
    }

    private static boolean nativeEvent(zombie.audio.GameSoundClip clip, String event) {
        String file = clip.getFile();
        return (file == null || file.isEmpty()) && (event.equals(clip.getEvent()) || ("event:/"+event).equals(clip.getEvent()));
    }

    private static boolean active() {
        KahluaTable session = owner;
        return session != null && session == LuaManager.env
            && GameWindow.states != null && GameWindow.states.current instanceof MainScreenState;
    }

    public static boolean blockEffect(String name) {
        if (name == null) return false;
        String event = stockEffect(name);
        if (event == null || !active()) return false;
        GameSound sound = GameSounds.getSound(name);
        return sound != null && !sound.clips.isEmpty() && sound.clips.stream().allMatch(clip -> nativeEvent(clip,event));
    }

    public static boolean blockEffectClip(zombie.audio.GameSoundClip clip) {
        if (clip == null || clip.gameSound == null || clip.gameSound.getName() == null) return false;
        if (!active()) return false;
        String name=clip.gameSound.getName();
        String event = stockEffect(name);
        return (event != null && nativeEvent(clip,event)) || nativeEvent(clip,"UI/MainMenu/Thunder")
            || nativeEvent(clip,"UI/MainMenu/Lamp") || ("MusicCombined".equals(name)
                && musicAddon!=LuaManager.env && isStock(clip.gameSound));
    }

    private static String stockEffect(String name) {
        return switch (name) {
            case "Thunder", "RumbleThunder" -> "World/Weather/Thunder";
            case "TelevisionStatic" -> "Object/Television/Static";
            default -> null;
        };
    }

    public static void stopStockTrack(SoundManager manager) {
        if (!active() || musicAddon==LuaManager.env || !isStockMusic()) return;
        try {
            FMODSoundEmitter emitter=(FMODSoundEmitter)AircraftRender.get(manager,"musicEmitter");
            long event=(Long)AircraftRender.get(manager,"musicCombinedEvent");
            if (emitter!=null && event!=0) {
                emitter.stopSound(event);
                AircraftRender.put(manager,"musicCombinedEvent",0L);
            }
        } catch (RuntimeException | LinkageError failure) {
            AircraftRender.failure("stock menu audio", failure);
        }
    }
}
