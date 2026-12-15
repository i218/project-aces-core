package vsc.render;
import org.lwjgl.opengl.*;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.core.textures.Texture;
/** Optional unbiased filtering for registered instrument overlays. No extra render pass. */
public final class AircraftCockpitFilter {
 private AircraftCockpitFilter() {}
 private static volatile boolean enabled;
 private static Object context;
 private static int flat,mipped,maxUnits;
 @LuaMethod(name="VSCSetCockpitStableFiltering",global=true)
 public static void enabled(boolean value){enabled=value;}
 public static boolean accepts(String name) {
  if(!enabled || name==null)return false;
  name=name.replace('\\','/');return InstrumentRender.overlay(name.substring(name.lastIndexOf('/')+1));
 }
 public static void bound(Object pass,int unit,int index) {
  if(!enabled)return;
  Texture[] textures=(Texture[])AircraftRender.get(pass,"drawn");
  if(index<0 || index>=textures.length || textures[index]==null)return;
  apply(textures[index].getName(),unit);
 }
 public static void apply(String name,int unit) {
  if(!accepts(name) || unit<0)return;
  // Native ModelPass.bind has already selected the unit and bound its texture.
  // Each subsequent native bind restores its own sampler, including unrelated models.
  Object current=GL.getCapabilities();
  if(context!=current){context=current;flat=0;mipped=0;maxUnits=GL11.glGetInteger(GL20.GL_MAX_COMBINED_TEXTURE_IMAGE_UNITS);}
  if(unit>=maxUnits)return;
  boolean mip=GL11.glGetTexLevelParameteri(GL11.GL_TEXTURE_2D,1,GL11.GL_TEXTURE_WIDTH)>0;
  int sampler=mip?mipped:flat;
  if(sampler==0){
   sampler=GL33.glGenSamplers();
   GL33.glSamplerParameteri(sampler,GL11.GL_TEXTURE_MIN_FILTER,mip?GL11.GL_LINEAR_MIPMAP_LINEAR:GL11.GL_LINEAR);
   GL33.glSamplerParameteri(sampler,GL11.GL_TEXTURE_MAG_FILTER,GL11.GL_LINEAR);
   GL33.glSamplerParameteri(sampler,GL11.GL_TEXTURE_WRAP_S,GL11.GL_REPEAT);
   GL33.glSamplerParameteri(sampler,GL11.GL_TEXTURE_WRAP_T,GL11.GL_REPEAT);
   GL33.glSamplerParameterf(sampler,GL14.GL_TEXTURE_LOD_BIAS,0);
   if(GL.getCapabilities().GL_EXT_texture_filter_anisotropic)
    GL33.glSamplerParameterf(sampler,EXTTextureFilterAnisotropic.GL_TEXTURE_MAX_ANISOTROPY_EXT,Math.min(16,GL11.glGetFloat(EXTTextureFilterAnisotropic.GL_MAX_TEXTURE_MAX_ANISOTROPY_EXT)));
   if(mip)mipped=sampler;else flat=sampler;
  }
  GL33.glBindSampler(unit,sampler);
 }
}
