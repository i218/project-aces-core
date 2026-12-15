package vsc.render;
import zombie.core.textures.Texture;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import se.krka.kahlua.integration.annotations.LuaMethod;
/** Viewpoint uses its own material renderer; keep registered aircraft emissive materials lit. */
public final class InstrumentRender {
 private InstrumentRender() {}
 private static volatile float hudBrightness=1.5f;
 private static final Set<String> hud=ConcurrentHashMap.newKeySet();
 private static final Set<String> emissive=ConcurrentHashMap.newKeySet(),overlays=ConcurrentHashMap.newKeySet();
 @LuaMethod(name="VSCClearAircraftEmissive",global=true)
 public static void clear(){emissive.clear();overlays.clear();hud.clear();}
 @LuaMethod(name="VSCRegisterAircraftEmissive",global=true)
 public static void register(String texture){
  if(texture==null || !texture.matches("[A-Za-z][A-Za-z0-9_]*\\.png") || texture.length()>128)throw new IllegalArgumentException("Invalid aircraft emissive texture");
  emissive.add(texture);
 }

 @LuaMethod(name="VSCRegisterAircraftInstrument",global=true)
 public static void registerInstrument(String texture){register(texture);overlays.add(texture);}
 @LuaMethod(name="VSCRegisterAircraftHUD",global=true)
 public static void registerHUD(String texture){registerInstrument(texture);hud.add(texture);}
 @LuaMethod(name="VSCSetAircraftHUDBrightness",global=true)
 public static void hudBrightness(double value){if(Double.isFinite(value))hudBrightness=(float)Math.max(0,Math.min(2,value));}
 public static boolean overlay(String file){return file!=null&&(overlays.contains(file)||overlays.contains(file+".png"));}
 public static void light(Object draws,int index) {
  Object[] textures=(Object[])AircraftRender.get(draws,"textures");
  if(index<0 || index>=textures.length || !(textures[index] instanceof Texture texture))return;
  String name=texture.getName();
  if(name==null)return;
  name=name.replace('\\','/');
  String file=name.substring(name.lastIndexOf('/')+1);
  if(!(emissive.contains(file)||emissive.contains(file+".png")))return;
  float[] values=(float[])AircraftRender.get(draws,"values");
  int offset=index*68+20;if(offset+3>=values.length)return;
  float gain=hud.contains(file)||hud.contains(file+".png")?hudBrightness:1f;
  values[offset]=gain;values[offset+1]=gain;values[offset+2]=gain;values[offset+3]=0;
 }
}
