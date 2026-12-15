package vsc.render;
import java.util.Comparator;
import org.lwjgl.opengl.GL11;
import org.lwjgl.opengl.GL14;
import zombie.core.skinnedmodel.model.ModelInstanceRenderData;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import zombie.core.skinnedmodel.shader.Shader;
import zombie.core.textures.Texture;
/** Separate glass pass; scoped to our shader/material, no simulation changes. */
public final class AircraftGlass {
 private AircraftGlass() {}
 private static final java.util.Set<String> transparent=java.util.concurrent.ConcurrentHashMap.newKeySet();
 @se.krka.kahlua.integration.annotations.LuaMethod(name="VSCClearAircraftTransparent",global=true)
 public static void clear(){transparent.clear();}
 @se.krka.kahlua.integration.annotations.LuaMethod(name="VSCRegisterAircraftTransparent",global=true)
 public static void register(String texture){
  if(texture==null || !texture.matches("[A-Za-z][A-Za-z0-9_]*\\.png") || texture.length()>128)throw new IllegalArgumentException("Invalid aircraft transparent texture");
  transparent.add(texture);
 }
 private static int orderClass(ModelInstanceRenderData data){
  if(glass(data))return 2;
  if(data!=null && data.modelInstance!=null && data.modelInstance.modelScript!=null){String shader=data.modelInstance.modelScript.getShaderName();if("vsc_exhaust".equals(shader)||"vsc_vortex".equals(shader)||"vsc_instruments".equals(shader)||"vsc_instruments_paged".equals(shader))return 1;}
  return 0;
 }
 public static boolean glass(ModelInstanceRenderData data){
  return data!=null && data.modelInstance!=null && data.modelInstance.modelScript!=null
      && ("vsc_glass".equals(data.modelInstance.modelScript.getShaderName())||"vsc_canopy_wear".equals(data.modelInstance.modelScript.getShaderName()));
 }
 public static void order(ModelSlotRenderData slot){
  if(slot==null || slot.modelData.stream().noneMatch(d->orderClass(d)>0))return;
  // Stable partition: body/frame/emissive instruments first, both glass parts last.
  slot.modelData.sort(Comparator.comparingInt(AircraftGlass::orderClass));
 }
 public static boolean begin(Shader shader){
  if(shader==null || !("vsc_glass".equals(shader.getName())||"vsc_canopy_wear".equals(shader.getName())||"vsc_exhaust".equals(shader.getName())||"vsc_vortex".equals(shader.getName())||"vsc_instruments".equals(shader.getName())||"vsc_instruments_paged".equals(shader.getName())))return false;
  GL11.glPushAttrib(GL11.GL_COLOR_BUFFER_BIT|GL11.GL_DEPTH_BUFFER_BIT|GL11.GL_POLYGON_BIT);
  GL11.glEnable(GL11.GL_BLEND);GL14.glBlendFuncSeparate(GL11.GL_SRC_ALPHA,GL11.GL_ONE_MINUS_SRC_ALPHA,GL11.GL_ONE,GL11.GL_ONE_MINUS_SRC_ALPHA);
  GL11.glDepthMask(false);GL11.glDisable(GL11.GL_CULL_FACE);
  return true;
 }
 public static void end(boolean active){if(active)GL11.glPopAttrib();}
 public static void viewpoint(Object draws,int index){
  Object[] textures=(Object[])AircraftRender.get(draws,"textures");
  if(index<0 || index>=textures.length || !(textures[index] instanceof Texture texture))return;
  String name=texture.getName();if(name==null)return;name=name.replace('\\','/');
  String file=name.substring(name.lastIndexOf('/')+1);
  boolean effect=transparent.contains(file)||transparent.contains(file+".png")||InstrumentRender.overlay(file);
  if(!effect){
   Object[] keys=(Object[])AircraftRender.get(draws,"keys");
   if(index>=keys.length || !(keys[index] instanceof zombie.core.skinnedmodel.model.ModelInstance instance) || instance.modelScript==null || !opaqueShader(instance.modelScript.getShaderName()))return;
   try{
    // VehicleCapture initializes GLASS on every leaf. A custom opaque surface
    // is not a window: keep it in the opaque depth/motion path, including rain.
    int[] flags=(int[])AircraftRender.get(draws,"flags");
    flags[index]&=~draws.getClass().getField("GLASS").getInt(null);
    float[] values=(float[])AircraftRender.get(draws,"values");values[index*68+55]=flags[index];
   }catch(ReflectiveOperationException e){throw new IllegalStateException("Viewpoint opaque aircraft flags",e);}
   return;
  }
  try {
   int[] flags=(int[])AircraftRender.get(draws,"flags"),cull=(int[])AircraftRender.get(draws,"cull"),material=(int[])AircraftRender.get(draws,"material");
   Class<?> type=draws.getClass();int glass=type.getField("GLASS").getInt(null),shadow=type.getField("SHADOW").getInt(null),solid=type.getField("SOLID").getInt(null);
   flags[index]=(flags[index]|glass)&~(shadow|solid);cull[index]=0;material[index]=-1;
  }catch(ReflectiveOperationException e){throw new IllegalStateException("Viewpoint glass flags",e);}
 }
 public static boolean opaqueShader(String name){
  return name!=null&&(name.equals("vsc_aircraft")||name.equals("vsc_surface")||name.startsWith("vsc_")&&(name.contains("_surface_")||name.contains("_aircraft_")));
 }
}
