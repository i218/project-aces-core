package vsc.render;
import java.util.*;
import org.joml.*;
import org.lwjgl.opengl.*;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.core.textures.Texture;
/** Bounded cosmetic billboards in the world's translucent pass, with native depth. */
public final class WorldParticleRender {
 private WorldParticleRender(){}
 private static volatile List<double[]> particles=List.of();
 private static volatile long updated;
 private static volatile CannonView.Camera lastCamera;
 private static volatile java.lang.reflect.Method terrain;
 private record Draw(Vector3f point,double[] values,float depth){}
 private static int program,vao;private static Texture texture;private static boolean failed;
 @LuaMethod(name="VSCSetWorldParticles",global=true)
 public static boolean set(String text){
  if(failed||text==null||text.length()>60000)return false;
  var rows=new ArrayList<double[]>();
  try{for(String row:text.split(";")){
   if(row.isEmpty())continue;if(rows.size()>=128)return false;
   String[] fields=row.split(",");if(fields.length!=9&&fields.length!=12)return false;double[] values=new double[fields.length];
   for(int i=0;i<values.length;i++){values[i]=Double.parseDouble(fields[i]);if(!Double.isFinite(values[i])||java.lang.Math.abs(values[i])>1e7)return false;}
   if(values[5]<=0||values[5]>3||values[6]<0||values[6]>1||values[7]<0||values[7]>1||values[8]!=0&&values[8]!=1&&values[8]!=2)return false;
   if(values.length==12)for(int i=9;i<12;i++)if(values[i]<0||values[i]>1)return false;
   rows.add(values);
  }}catch(NumberFormatException e){return false;}
  particles=List.copyOf(rows);if(rows.isEmpty())lastCamera=null;updated=System.nanoTime();return true;
 }
 public static Vector3f relative(CannonView.Camera c,double[] p)throws Exception {
  // Ground emission uses the native floor level. Keep its terrain datum anchored
  // at emission, so an already released puff does not stick to a moving hill/cliff.
  float lift=0;
  if(c.relief()!=null){var method=terrain;
   if(method==null||method.getDeclaringClass()!=c.relief().getClass())terrain=method=c.relief().getClass().getMethod("scene",double.class,double.class);
   lift=((Number)method.invoke(c.relief(),p[3],p[4])).floatValue();}
  return new Vector3f((float)-(p[0]-c.x()),(float)(p[1]-c.z())+lift,(float)-(p[2]-c.y()));
 }
 @LuaMethod(name="VSCProjectWorldParticle",global=true)
 public static String project(double x,double y,double z,double ax,double az){
  var c=lastCamera;if(c==null||System.nanoTime()-c.at()>500_000_000L)return "";
  try{Vector4f clip=c.matrix().transform(new Vector4f(relative(c,new double[]{x,y,z,ax,az}),1));
   if(clip.w<=.05f||clip.z < -clip.w)return "";float[] screen={clip.x/clip.w,clip.y/clip.w};
   if(c.panini()!=null)c.panini().getClass().getMethod("toScreen",float.class,float.class,float[].class).invoke(c.panini(),screen[0],screen[1],screen);
   return Float.isFinite(screen[0]+screen[1])?screen[0]+"|"+screen[1]:"";
  }catch(Exception e){return "";}
 }
 private static int shader(int kind,String source){int id=GL20.glCreateShader(kind);GL20.glShaderSource(id,source);GL20.glCompileShader(id);if(GL20.glGetShaderi(id,GL20.GL_COMPILE_STATUS)==0)throw new IllegalStateException(GL20.glGetShaderInfoLog(id));return id;}
 public static void init(){
  if(program!=0)return;
  int vertex=shader(GL20.GL_VERTEX_SHADER,"#version 330 core\nuniform mat4 vp;uniform vec3 centre,right,up;uniform float radius;out vec2 uv;void main(){vec2 q=vec2((gl_VertexID&1)==0?-1:1,(gl_VertexID&2)==0?-1:1);uv=(q+1)*.5;gl_Position=vp*vec4(centre+(right*q.x+up*q.y)*radius,1);}");
  int fragment=shader(GL20.GL_FRAGMENT_SHADER,"#version 330 core\nuniform sampler2D sceneDepth,sprite;uniform vec4 uvRect;uniform float opacity,light;uniform vec3 tint=vec3(1);in vec2 uv;out vec4 colour;void main(){vec2 pixel=gl_FragCoord.xy/vec2(textureSize(sceneDepth,0));if(gl_FragCoord.z>texture(sceneDepth,pixel).r+.000001)discard;vec4 smoke=texture(sprite,uvRect.xy+uv*uvRect.zw);float a=smoke.a*opacity;if(a<.002)discard;colour=vec4(smoke.rgb*light*tint,a);}");
  int p=GL20.glCreateProgram();try{GL20.glAttachShader(p,vertex);GL20.glAttachShader(p,fragment);GL20.glLinkProgram(p);if(GL20.glGetProgrami(p,GL20.GL_LINK_STATUS)==0)throw new IllegalStateException(GL20.glGetProgramInfoLog(p));program=p;vao=GL30.glGenVertexArrays();}
  finally{GL20.glDeleteShader(vertex);GL20.glDeleteShader(fragment);}
 }
 public static void draw(Object scene){
  CannonView.Camera camera=CannonView.scene(scene);lastCamera=camera;
  var snapshot=particles;
  if(failed||camera==null||snapshot.isEmpty()||System.nanoTime()-updated>500_000_000L)return;
  int oldProgram=GL11.glGetInteger(GL20.GL_CURRENT_PROGRAM),oldVao=GL11.glGetInteger(GL30.GL_VERTEX_ARRAY_BINDING),active=GL11.glGetInteger(GL13.GL_ACTIVE_TEXTURE);
  int[] textures=new int[2],samplers=new int[2];for(int i=0;i<2;i++){GL13.glActiveTexture(GL13.GL_TEXTURE0+i);textures[i]=GL11.glGetInteger(GL11.GL_TEXTURE_BINDING_2D);samplers[i]=GL11.glGetInteger(GL33.GL_SAMPLER_BINDING);}
  GL11.glPushAttrib(GL11.GL_COLOR_BUFFER_BIT|GL11.GL_DEPTH_BUFFER_BIT|GL11.GL_ENABLE_BIT);
  try{
   init();if(texture==null){var sheet=Texture.getSharedTexture("media/textures/FireSmokes.png");if(sheet==null)return;texture=sheet.split(0,128,128,128);}
   Object targets=AircraftRender.field(Class.forName("viewpoint.render.WorldRenderer"),"targets").get(null);
   GL20.glUseProgram(program);GL30.glBindVertexArray(vao);
   GL13.glActiveTexture(GL13.GL_TEXTURE0);GL33.glBindSampler(0,0);GL11.glBindTexture(GL11.GL_TEXTURE_2D,((Number)AircraftRender.get(targets,"depth")).intValue());
   GL13.glActiveTexture(GL13.GL_TEXTURE1);GL33.glBindSampler(1,0);GL11.glBindTexture(GL11.GL_TEXTURE_2D,texture.getID());
   GL20.glUniform1i(GL20.glGetUniformLocation(program,"sceneDepth"),0);GL20.glUniform1i(GL20.glGetUniformLocation(program,"sprite"),1);
   GL20.glUniform4f(GL20.glGetUniformLocation(program,"uvRect"),texture.getXStart(),texture.getYStart(),texture.getXEnd()-texture.getXStart(),texture.getYEnd()-texture.getYStart());
   GL20.glUniformMatrix4fv(GL20.glGetUniformLocation(program,"vp"),false,camera.matrix().get(new float[16]));
   Matrix4f inverse=new Matrix4f(camera.matrix()).invert();Vector3f right=inverse.transformDirection(new Vector3f(1,0,0)).normalize(),up=inverse.transformDirection(new Vector3f(0,1,0)).normalize();
   GL20.glUniform3f(GL20.glGetUniformLocation(program,"right"),right.x,right.y,right.z);GL20.glUniform3f(GL20.glGetUniformLocation(program,"up"),up.x,up.y,up.z);
   GL11.glEnable(GL11.GL_BLEND);GL14.glBlendFuncSeparate(GL11.GL_SRC_ALPHA,GL11.GL_ONE_MINUS_SRC_ALPHA,GL11.GL_ONE,GL11.GL_ONE_MINUS_SRC_ALPHA);GL11.glDisable(GL11.GL_DEPTH_TEST);GL11.glDisable(GL11.GL_CULL_FACE);GL11.glDepthMask(false);
   var rows=new ArrayList<Draw>();
   for(double[] p:snapshot){Vector3f point=relative(camera,p);Vector4f clip=camera.matrix().transform(new Vector4f(point,1));if(clip.w>.05f)rows.add(new Draw(point,p,clip.z/clip.w));}
   rows.sort(Comparator.comparingDouble((Draw d)->-d.depth));
   for(Draw row:rows){double[] p=row.values;Vector3f point=row.point;GL20.glUniform3f(GL20.glGetUniformLocation(program,"centre"),point.x,point.y,point.z);GL20.glUniform1f(GL20.glGetUniformLocation(program,"radius"),(float)p[5]);GL20.glUniform1f(GL20.glGetUniformLocation(program,"opacity"),(float)p[6]);GL20.glUniform1f(GL20.glGetUniformLocation(program,"light"),(float)p[7]);GL20.glUniform3f(GL20.glGetUniformLocation(program,"tint"),p.length==12?(float)p[9]:1,p.length==12?(float)p[10]:1,p.length==12?(float)p[11]:1);GL11.glDrawArrays(GL11.GL_TRIANGLE_STRIP,0,4);}
  }catch(Throwable e){failed=true;AircraftRender.failure("world particles",e);}
  finally{GL11.glPopAttrib();GL20.glUseProgram(oldProgram);GL30.glBindVertexArray(oldVao);for(int i=0;i<2;i++){GL13.glActiveTexture(GL13.GL_TEXTURE0+i);GL11.glBindTexture(GL11.GL_TEXTURE_2D,textures[i]);GL33.glBindSampler(i,samplers[i]);}GL13.glActiveTexture(active);}
 }
}
