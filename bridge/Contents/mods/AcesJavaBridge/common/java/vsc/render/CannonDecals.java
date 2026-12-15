package vsc.render;
import java.util.*;
import org.joml.*;
import org.lwjgl.opengl.*;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.iso.IsoObject;
/** Original bounded surface decals. World depth clips marks behind nearer geometry. */
public final class CannonDecals {
 private CannonDecals(){}
 private record Mark(double x,double y,double z,boolean north){}
 private static final Map<IsoObject,List<Mark>> objects=Collections.synchronizedMap(new WeakHashMap<>());
 private static int program,vao;private static boolean failed;
 public static final String VERT="""
 #version 330 core
 uniform mat4 vp;uniform vec3 centre;uniform vec3 tangent;out vec2 uv;
 const vec2 q[6]=vec2[](vec2(-1,-1),vec2(1,-1),vec2(1,1),vec2(-1,-1),vec2(1,1),vec2(-1,1));
 void main(){uv=q[gl_VertexID];gl_Position=vp*vec4(centre+tangent*uv.x*.09+vec3(0,uv.y*.09,0),1);}
 """;
 public static final String FRAG="""
 #version 330 core
 uniform sampler2D sceneDepth;out vec4 colour;in vec2 uv;
 void main(){
  ivec2 size=textureSize(sceneDepth,0);vec2 pixel=gl_FragCoord.xy/vec2(size);
  float d=texture(sceneDepth,pixel).r;
  if(gl_FragCoord.z>d+.000003)discard;
  float a=atan(uv.y,uv.x);float r=length(uv)*(1+.09*sin(a*7)+.06*cos(a*13));
  if(r>.98)discard;
  float hole=1-smoothstep(.28,.45,r);float scuff=(1-smoothstep(.70,.98,r))*.55;
  colour=vec4(mix(vec3(.16,.13,.09),vec3(.009),hole),max(hole,scuff));
 }
 """;
 @LuaMethod(name="VSCClearCannonMarks",global=true)
 public static void clear(){objects.clear();}
 @LuaMethod(name="VSCSetCannonMarks",global=true)
 public static void set(IsoObject object,String text){
  if(object==null)return;if(text==null||text.isEmpty()){objects.remove(object);return;}
  if(text.length()>2048)return;List<Mark> result=new ArrayList<>();
  try{for(String row:text.split(";")){
   if(result.size()>=8)break;String[] f=row.split(",");if(f.length!=4)continue;
   double x=Double.parseDouble(f[0]),y=Double.parseDouble(f[1]),z=Double.parseDouble(f[2]);
   if(!Double.isFinite(x+y+z)||java.lang.Math.abs(x-object.getX())>1.1||java.lang.Math.abs(z-object.getY())>1.1||java.lang.Math.abs(y-object.getZ()*AircraftRender.HEIGHT_SCALE)>3)continue;
   if(!f[3].equals("N")&&!f[3].equals("W"))continue;result.add(new Mark(x,y,z,f[3].equals("N")));
  }}catch(NumberFormatException ignored){return;}
  synchronized(objects){if(objects.size()>=512&&!objects.containsKey(object)){var i=objects.keySet().iterator();if(i.hasNext()){i.next();i.remove();}}objects.put(object,List.copyOf(result));}
 }
 private static int shader(int type,String source){
  int id=GL20.glCreateShader(type);GL20.glShaderSource(id,source);GL20.glCompileShader(id);
  if(GL20.glGetShaderi(id,GL20.GL_COMPILE_STATUS)==0)throw new IllegalStateException(GL20.glGetShaderInfoLog(id));return id;
 }
 public static void init(){
  if(program!=0)return;int p=GL20.glCreateProgram(),v=shader(GL20.GL_VERTEX_SHADER,VERT),f=shader(GL20.GL_FRAGMENT_SHADER,FRAG);
  try{GL20.glAttachShader(p,v);GL20.glAttachShader(p,f);GL20.glLinkProgram(p);
   if(GL20.glGetProgrami(p,GL20.GL_LINK_STATUS)==0)throw new IllegalStateException(GL20.glGetProgramInfoLog(p));
   program=p;vao=GL30.glGenVertexArrays();
  }finally{GL20.glDeleteShader(v);GL20.glDeleteShader(f);}
 }
 public static void draw(Object scene){
  if(failed||objects.isEmpty())return;CannonView.Camera camera=CannonView.scene(scene);if(camera==null)return;
  int oldProgram=GL11.glGetInteger(GL20.GL_CURRENT_PROGRAM),oldVao=GL11.glGetInteger(GL30.GL_VERTEX_ARRAY_BINDING),active=GL11.glGetInteger(GL13.GL_ACTIVE_TEXTURE);
  GL13.glActiveTexture(GL13.GL_TEXTURE0);int oldTexture=GL11.glGetInteger(GL11.GL_TEXTURE_BINDING_2D);
  GL11.glPushAttrib(GL11.GL_COLOR_BUFFER_BIT|GL11.GL_DEPTH_BUFFER_BIT|GL11.GL_POLYGON_BIT|GL11.GL_ENABLE_BIT);
  try{
   init();Class<?> renderer=Class.forName("viewpoint.render.WorldRenderer");Object targets=AircraftRender.field(renderer,"targets").get(null);
   int depth=((Number)AircraftRender.get(targets,"depth")).intValue();
   GL20.glUseProgram(program);GL30.glBindVertexArray(vao);GL11.glBindTexture(GL11.GL_TEXTURE_2D,depth);
   GL20.glUniform1i(GL20.glGetUniformLocation(program,"sceneDepth"),0);
   GL20.glUniformMatrix4fv(GL20.glGetUniformLocation(program,"vp"),false,camera.matrix().get(new float[16]));
   GL11.glEnable(GL11.GL_BLEND);GL14.glBlendFuncSeparate(GL11.GL_SRC_ALPHA,GL11.GL_ONE_MINUS_SRC_ALPHA,GL11.GL_ONE,GL11.GL_ONE_MINUS_SRC_ALPHA);
   GL11.glDisable(GL11.GL_CULL_FACE);GL11.glDisable(GL11.GL_DEPTH_TEST);GL11.glDepthMask(false);
   List<Mark> visible=new ArrayList<>();synchronized(objects){
    for(var e:objects.entrySet())if(e.getKey().getObjectIndex()>=0)visible.addAll(e.getValue());
   }
   for(Mark mark:visible){
    Vector3f p=CannonView.relative(camera,mark.x,mark.y,mark.z);
    if(p.lengthSquared()>400*400)continue;
    // Face toward the actual camera; offset is below one centimetre.
    var eye=new Vector3f(camera.matrix().invert(new Matrix4f()).transformPosition(new Vector3f(0,0,-1)));
    if(mark.north)p.z+=java.lang.Math.copySign(.006f,eye.z-p.z);else p.x+=java.lang.Math.copySign(.006f,eye.x-p.x);
    GL20.glUniform3f(GL20.glGetUniformLocation(program,"centre"),p.x,p.y,p.z);
    GL20.glUniform3f(GL20.glGetUniformLocation(program,"tangent"),mark.north?1:0,0,mark.north?0:1);
    GL11.glDrawArrays(GL11.GL_TRIANGLES,0,6);
   }
  }catch(Throwable error){failed=true;AircraftRender.failure("cannon surface marks",error);}
  finally{GL11.glPopAttrib();GL20.glUseProgram(oldProgram);GL30.glBindVertexArray(oldVao);GL11.glBindTexture(GL11.GL_TEXTURE_2D,oldTexture);GL13.glActiveTexture(active);}
 }
}
