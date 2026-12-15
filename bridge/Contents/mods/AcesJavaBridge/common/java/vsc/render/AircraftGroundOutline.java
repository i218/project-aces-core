package vsc.render;
import java.lang.reflect.Field;
import java.util.Locale;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import zombie.core.Core;
import zombie.inventory.InventoryItem;
import zombie.core.skinnedmodel.model.Model;
/** A small atlas is used only as a contour mask. The actual item stays a native
 * full-resolution model, including its original depth, scale and rotation. */
public final class AircraftGroundOutline {

 private AircraftGroundOutline(){}
 public static boolean owned(InventoryItem item){
  String name=item==null?null:item.getWorldStaticItem();
  return name!=null && name.toLowerCase(Locale.ROOT).matches("(?:base\\.)?vsc.*");
 }
 private static Object field(Object owner,String name)throws ReflectiveOperationException{
  Field f=owner.getClass().getDeclaredField(name);f.setAccessible(true);return f.get(owner);
 }
 public static boolean params(Object params){
  try{Model m=(Model)field(params,"model");return m!=null && m.name!=null && m.name.toLowerCase(Locale.ROOT).startsWith("vsc");}
  catch(ReflectiveOperationException|RuntimeException e){return false;}
 }
 public static boolean texture(Object texture){
  try{return params(field(texture,"itemParams"));}catch(ReflectiveOperationException|RuntimeException e){return false;}
 }
 public static float factor(Object params){
  if(!params(params))return 1;
  try{
   Model model=(Model)field(params,"model");
   if(model.mesh==null)return 1;
   Vector3f angle=(Vector3f)field(params,"angle");
   float zoom=Boolean.TRUE.equals(field(params,"maxZoomIsOne"))?1:2.5f;
   Matrix4f view=new Matrix4f().scale(Core.scale*Core.getTileScale()/2f)
    .rotateX(0.5235988f).rotateY(2.3561945f).scale(-1.5f*zoom,1.5f*zoom,1.5f*zoom)
    .rotateXYZ((float)Math.toRadians(angle.x),(float)Math.toRadians(angle.y),(float)Math.toRadians(angle.z))
    .mul((Matrix4f)field(params,"transform"));
   Matrix4f projection=new Matrix4f().setOrtho(-0.26666668f,0.26666668f,0.26666668f,-0.26666668f,-10,10).mul(view);
   Vector3f min=model.mesh.minXyz,max=model.mesh.maxXyz,v=new Vector3f();
   float x0=Float.POSITIVE_INFINITY,y0=x0,x1=Float.NEGATIVE_INFINITY,y1=x1;
   for(int i=0;i<8;i++){
    projection.transformProject(v.set((i&1)==0?min.x:max.x,(i&2)==0?min.y:max.y,(i&4)==0?min.z:max.z));
    x0=Math.min(x0,v.x);x1=Math.max(x1,v.x);y0=Math.min(y0,v.y);y1=Math.max(y1,v.y);
   }
   // Native bounds use the 512 viewport, then double it; reserve padding/alignment.
   float span=Math.max(x1-x0,y1-y0)*512f,factor=1;
   while(Float.isFinite(span)&&span*factor>448f&&factor>1f/64)factor*=.5f;
   return factor;
  }catch(ReflectiveOperationException|RuntimeException e){return 1;}
 }
 public static void projection(Object job,Matrix4f projection){
  try{float factor=factor(field(job,"itemParams"));projection.scale(factor,factor,1);}
  catch(ReflectiveOperationException|RuntimeException e){/* Native rendering remains available. */}
 }
 public static float size(Object texture,float value){
  try{return value/factor(field(texture,"itemParams"));}catch(ReflectiveOperationException|RuntimeException e){return value;}
 }
 public static float position(Object texture,float origin,float value){
  return origin+size(texture,value-origin);
 }
}
