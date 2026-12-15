package vsc.render;
import java.util.*;
import org.joml.Vector3f;
import org.lwjgl.opengl.*;
import se.krka.kahlua.integration.annotations.LuaMethod;
/** Cosmetic immutable segments, depth-clipped against the same scene as aircraft and terrain. */
public final class CannonTracers {
 private CannonTracers(){}
 private static volatile List<double[]> lines=List.of();
 private static volatile long updated;
 private static int program,vao;
 private static boolean failed;
 @LuaMethod(name="VSCSetCannonTracers",global=true)
 public static boolean set(String text){
  if(failed)return false;
  if(text==null||text.length()>30000)return false;
  var result=new ArrayList<double[]>();
  try{for(String row:text.split(";")){
   if(row.isEmpty())continue;
   if(result.size()>=96)return false;
   String[] parts=row.split(",");if(parts.length!=6)return false;
   double[] p=new double[6];for(int i=0;i<6;i++){p[i]=Double.parseDouble(parts[i]);if(!Double.isFinite(p[i]))return false;}
   result.add(p);
  }}catch(NumberFormatException e){return false;}
  lines=List.copyOf(result);updated=System.nanoTime();return true;
 }
 private static int shader(int type,String source){
  int s=GL20.glCreateShader(type);GL20.glShaderSource(s,source);GL20.glCompileShader(s);
  if(GL20.glGetShaderi(s,GL20.GL_COMPILE_STATUS)==0)throw new IllegalStateException(GL20.glGetShaderInfoLog(s));return s;
 }
 public static void init(){
  if(program!=0)return;
  int v=shader(GL20.GL_VERTEX_SHADER,"#version 330 core\nuniform mat4 vp;uniform vec3 head;uniform vec3 tail;void main(){gl_Position=vp*vec4(gl_VertexID==0?tail:head,1);}");
  int f=shader(GL20.GL_FRAGMENT_SHADER,"#version 330 core\nuniform sampler2D sceneDepth;out vec4 colour;void main(){vec2 uv=gl_FragCoord.xy/vec2(textureSize(sceneDepth,0));if(gl_FragCoord.z>texture(sceneDepth,uv).r+.000001)discard;colour=vec4(1,.91,.48,1);}");
  int p=GL20.glCreateProgram();try{GL20.glAttachShader(p,v);GL20.glAttachShader(p,f);GL20.glLinkProgram(p);
   if(GL20.glGetProgrami(p,GL20.GL_LINK_STATUS)==0)throw new IllegalStateException(GL20.glGetProgramInfoLog(p));program=p;vao=GL30.glGenVertexArrays();
  }finally{GL20.glDeleteShader(v);GL20.glDeleteShader(f);}
 }
 public static void draw(Object scene){
  var snapshot=lines;var camera=CannonView.scene(scene);
  if(failed||snapshot.isEmpty()||camera==null||!AircraftTemporal.active(scene)||System.nanoTime()-updated>500_000_000L)return;
  int oldProgram=GL11.glGetInteger(GL20.GL_CURRENT_PROGRAM),oldVao=GL11.glGetInteger(GL30.GL_VERTEX_ARRAY_BINDING),active=GL11.glGetInteger(GL13.GL_ACTIVE_TEXTURE);
  GL13.glActiveTexture(GL13.GL_TEXTURE0);int texture=GL11.glGetInteger(GL11.GL_TEXTURE_BINDING_2D),sampler=GL11.glGetInteger(GL33.GL_SAMPLER_BINDING);
  GL11.glPushAttrib(GL11.GL_COLOR_BUFFER_BIT|GL11.GL_DEPTH_BUFFER_BIT|GL11.GL_ENABLE_BIT|GL11.GL_LINE_BIT);
  try{init();Object targets=AircraftRender.field(Class.forName("viewpoint.render.WorldRenderer"),"targets").get(null);
   GL20.glUseProgram(program);GL30.glBindVertexArray(vao);GL33.glBindSampler(0,0);GL11.glBindTexture(GL11.GL_TEXTURE_2D,((Number)AircraftRender.get(targets,"depth")).intValue());
   GL20.glUniform1i(GL20.glGetUniformLocation(program,"sceneDepth"),0);
   GL20.glUniformMatrix4fv(GL20.glGetUniformLocation(program,"vp"),false,camera.matrix().get(new float[16]));
   GL11.glDisable(GL11.GL_BLEND);GL11.glDisable(GL11.GL_DEPTH_TEST);GL11.glDepthMask(false);GL11.glLineWidth(1);
   // A tracer is in physical airspace. The terrain-only relief offset would
   // add a different lift to each end as the segment passes over uneven ground.
   for(var line:snapshot){Vector3f a=CannonView.airRelative(camera,line[0],line[1],line[2]),b=CannonView.airRelative(camera,line[3],line[4],line[5]);
    GL20.glUniform3f(GL20.glGetUniformLocation(program,"head"),a.x,a.y,a.z);GL20.glUniform3f(GL20.glGetUniformLocation(program,"tail"),b.x,b.y,b.z);GL11.glDrawArrays(GL11.GL_LINES,0,2);
   }
  }catch(Throwable e){failed=true;AircraftRender.failure("cannon tracer depth",e);}
  finally{GL11.glPopAttrib();GL20.glUseProgram(oldProgram);GL30.glBindVertexArray(oldVao);GL11.glBindTexture(GL11.GL_TEXTURE_2D,texture);GL33.glBindSampler(0,sampler);GL13.glActiveTexture(active);}
 }
}
