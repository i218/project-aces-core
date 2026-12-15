package vsc.render;

import java.nio.file.*;
import java.util.*;
import org.lwjgl.BufferUtils;
import org.lwjgl.opengl.*;
import zombie.characters.IsoPlayer;
import zombie.core.SpriteRenderer;
import zombie.core.opengl.RenderSettings;
import zombie.core.textures.TextureDraw;
import zombie.iso.*;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.vehicles.BaseVehicle;

/** Aerial ground imagery, independent of Viewpoint and the gameplay chunk loader. */
public final class AircraftIsoTerrain {
 private AircraftIsoTerrain(){}
 public static final int MAX_QUADS=2048,MAX_GPU_TILES=48;
 private static final IsoTerrainCache cache=new IsoTerrainCache();
 public record Quad(IsoTerrainCache.Key key,double x0,double y0,double x1,double y1,float u0,float v0,float u1,float v1){}
 public record Frame(double x,double y,double anchorX,double anchorY,double pixels,int width,int height,float light,float alpha,List<Quad> quads){}
 private static final LinkedHashMap<IsoTerrainCache.Key,Integer> textures=new LinkedHashMap<>(64,.75f,true);
 private static final Map<Path,IsoTerrainCache.Info> known=new HashMap<>();
 private static volatile boolean dirty;
 private static volatile long generation;
 private static volatile boolean failed;
 private static volatile int gpuTiles;
 private static volatile Set<IsoTerrainCache.Key> resident=Set.of();
 private static BaseVehicle owner;
 private static List<Quad> quads=List.of();
 private static double lastX=Double.NaN,lastY,lastPixels;private static long lastBuild;
 private static int program,vao,vbo;
 private static java.nio.FloatBuffer scratch;
 private static java.nio.ByteBuffer upload;
 private static List<Quad> renderedQuads;
 private static Map<IsoTerrainCache.Key,List<Quad>> groups=Map.of();
 public static void retry(){failed=false;}
 @se.krka.kahlua.integration.annotations.LuaMethod(name="VSCJavaIsometricStatus",global=true)
 public static String status(){return "height="+AircraftIsoView.enabled+" terrain="+AircraftIsoView.terrain+" failed="+failed+" active="+(owner!=null)+" cpuTiles="+cache.cached()+" gpuTiles="+gpuTiles+" pending="+cache.pending()+" quads="+quads.size();}
 public static double[] project(Frame f,double x,double y){return new double[]{f.anchorX+(x-f.x-y+f.y)*f.pixels,f.anchorY+(x-f.x+y-f.y)*f.pixels*.5};}
 public static int level(IsoTerrainCache.Info info,double pixels){int level=0;while(level<info.maxLevel()&&info.span(level)*pixels<384)level++;return level;}
 public static boolean localSession(boolean server,boolean client,boolean connected,int localPlayers){
  return !server&&(!client||connected)&&localPlayers==1;
 }
 public static synchronized void release(){
  if(owner==null&&quads.isEmpty()&&cache.pending()==0&&cache.cached()==0&&known.isEmpty())return;
  generation++;owner=null;quads=List.of();known.clear();lastX=Double.NaN;lastBuild=0;cache.close();dirty=true;
  zombie.core.opengl.RenderThread.invokeOnRenderContext(()->{if(dirty)clearTextures();});
 }
 private static List<Quad> collect(double x,double y,double pixels,int width,int height){
  double radius=Math.min(8192,(width+height*2.0)/(4*pixels)+512);
  int x0=(int)Math.floor((x-radius)/256),x1=(int)Math.floor((x+radius)/256);
  int y0=(int)Math.floor((y-radius)/256),y1=(int)Math.floor((y+radius)/256);
  var cells=new ArrayList<int[]>();
  for(int cy=y0;cy<=y1;cy++)for(int cx=x0;cx<=x1;cx++)cells.add(new int[]{cx,cy});
  cells.sort(Comparator.comparingDouble(c->{double dx=c[0]*256.0+128-x,dy=c[1]*256.0+128-y;return dx*dx+dy*dy;}));
  var result=new ArrayList<Quad>();Set<IsoTerrainCache.Key> wanted=new HashSet<>();
  var sources=new IdentityHashMap<MapFiles,IsoTerrainCache.Info>();
  for(var cell:cells){
   if(result.size()>=MAX_QUADS)break;
   MapFiles selected=null;
   for(MapFiles file:IsoLot.MapFiles)if(file.hasCell(cell[0],cell[1])){selected=file;break;}
   if(selected==null)continue;
   if(!sources.containsKey(selected))sources.put(selected,cache.source(Path.of(selected.mapDirectoryAbsolutePath,"pyramid.zip")));
   IsoTerrainCache.Info info=sources.get(selected);if(info==null)continue;Path path=info.path();known.put(path,info);
   double ax=Math.max(cell[0]*256.0,info.minX()),ay=Math.max(cell[1]*256.0,info.minY());
   double bx=Math.min(cell[0]*256.0+256,info.maxX()),by=Math.min(cell[1]*256.0+256,info.maxY());
   if(bx<=ax||by<=ay)continue;
   int z=level(info,pixels);double span=info.span(z);
   int tx0=(int)Math.floor((ax-info.minX())/span),ty0=(int)Math.floor((ay-info.minY())/span);
   int tx1=(int)Math.floor((bx-info.minX()-.001)/span),ty1=(int)Math.floor((by-info.minY()-.001)/span);
   for(int ty=ty0;ty<=ty1;ty++)for(int tx=tx0;tx<=tx1;tx++){
    if(result.size()>=MAX_QUADS)continue;
    var key=new IsoTerrainCache.Key(path,z,tx,ty);
    if(!wanted.contains(key)&&wanted.size()>=MAX_GPU_TILES)continue;wanted.add(key);if(!resident.contains(key))cache.request(key);
    double ox=info.minX()+tx*span,oy=info.minY()+ty*span;
    double a=Math.max(ax,ox),b=Math.max(ay,oy),c=Math.min(bx,ox+span),d=Math.min(by,oy+span);
    result.add(new Quad(key,a,b,c,d,(float)((a-ox)/span),(float)((b-oy)/span),(float)((c-ox)/span),(float)((d-oy)/span)));
   }
  }
  return List.copyOf(result);
 }
 public static void queue(){
  var person=IsoCamera.getCameraCharacter();BaseVehicle vehicle=AircraftRender.aircraft(person);
  boolean active=!failed&&AircraftIsoView.active()&&AircraftIsoView.terrain&&vehicle!=null
   &&person instanceof IsoPlayer player&&player.isLocalPlayer()&&!player.isDead()
   &&!vehicle.isRemovedFromWorld()&&AircraftIsoView.airborne(vehicle)
   &&localSession(GameServer.server,GameClient.client,GameClient.connection!=null,IsoPlayer.numPlayers);
  double height=active?vehicle.jniTransform.origin.y:0;
  if(!active||!Double.isFinite(height)||height<24){release();if(dirty)SpriteRenderer.instance.drawGeneric(new Drawer(null));return;}
  var state=IsoCamera.frameState;int width=state.offscreenWidth,heightPixels=state.offscreenHeight;
  float shown=AircraftIsoView.height((float)height)/AircraftRender.HEIGHT_SCALE;
  double x=vehicle.getX(),y=vehicle.getY();
  double anchorX=IsoUtils.XToScreen((float)x,(float)y,shown,0)-state.offX;
  double anchorY=IsoUtils.YToScreen((float)x,(float)y,shown,0)-state.offY+Math.min(height*2,heightPixels*.18);
  double nativePixels=IsoUtils.XToScreen((float)x+1,(float)y,shown,0)-IsoUtils.XToScreen((float)x,(float)y,shown,0);
  double pixels=nativePixels*AircraftIsoView.scale(height);if(!Double.isFinite(pixels)||pixels<=0||width<=0||heightPixels<=0)return;
  long now=System.nanoTime()/1000000;
  if(owner!=vehicle){release();owner=vehicle;}
  if(!Double.isFinite(lastX)||now-lastBuild>250||Math.abs(x-lastX)+Math.abs(y-lastY)>32||Math.abs(pixels-lastPixels)>lastPixels*.03){
   quads=collect(x,y,pixels,width,heightPixels);lastX=x;lastY=y;lastPixels=pixels;lastBuild=now;
  }
  // Request unfinished tiles again: the pending queue is intentionally bounded.
  for(Quad q:quads)if(!resident.contains(q.key))cache.request(q.key);
  float light=RenderSettings.getInstance().getAmbientForPlayer(state.playerIndex);
  if(!Float.isFinite(light))return;
  SpriteRenderer.instance.drawGeneric(new Drawer(new Frame(x,y,anchorX,anchorY,pixels,width,heightPixels,Math.max(0,Math.min(1,light)),(float)Math.min(1,(height-24)/24),quads)));
 }
 private static int shader(int kind,String source){int s=GL20.glCreateShader(kind);GL20.glShaderSource(s,source);GL20.glCompileShader(s);if(GL20.glGetShaderi(s,GL20.GL_COMPILE_STATUS)==0){String log=GL20.glGetShaderInfoLog(s);GL20.glDeleteShader(s);throw new IllegalStateException(log);}return s;}
 public static void init(){
  if(program!=0)return;
  int vs=shader(GL20.GL_VERTEX_SHADER,"#version 330\nlayout(location=0)in vec2 position;layout(location=1)in vec2 uv;uniform vec2 viewport;out vec2 tex;void main(){tex=uv;gl_Position=vec4(position.x/viewport.x*2-1,1-position.y/viewport.y*2,.999998,1);}");
  int fs;try{fs=shader(GL20.GL_FRAGMENT_SHADER,"#version 330\nin vec2 tex;uniform sampler2D image;uniform float light,alpha;out vec4 colour;void main(){vec4 c=texture(image,tex);colour=vec4(c.rgb*light,c.a*alpha);}");}catch(Throwable error){GL20.glDeleteShader(vs);throw error;}
  int p=GL20.glCreateProgram();try{GL20.glAttachShader(p,vs);GL20.glAttachShader(p,fs);GL20.glLinkProgram(p);if(GL20.glGetProgrami(p,GL20.GL_LINK_STATUS)==0)throw new IllegalStateException(GL20.glGetProgramInfoLog(p));program=p;vao=GL30.glGenVertexArrays();vbo=GL15.glGenBuffers();scratch=BufferUtils.createFloatBuffer(MAX_QUADS*24);upload=BufferUtils.createByteBuffer(IsoTerrainCache.PIXELS*IsoTerrainCache.PIXELS*4);}finally{GL20.glDeleteShader(vs);GL20.glDeleteShader(fs);if(program!=p)GL20.glDeleteProgram(p);}
 }
 private static void vertex(java.nio.FloatBuffer b,Frame f,double x,double y,float u,float v){b.put((float)(f.anchorX+(x-f.x-y+f.y)*f.pixels)).put((float)(f.anchorY+(x-f.x+y-f.y)*f.pixels*.5)).put(u).put(v);}
 private static void clearTextures(){for(int id:textures.values())GL11.glDeleteTextures(id);textures.clear();gpuTiles=0;resident=Set.of();renderedQuads=null;groups=Map.of();scratch=null;upload=null;if(program!=0)GL20.glDeleteProgram(program);if(vao!=0)GL30.glDeleteVertexArrays(vao);if(vbo!=0)GL15.glDeleteBuffers(vbo);program=vao=vbo=0;dirty=false;}
 public static void draw(Frame frame){
  if(dirty)clearTextures();if(frame==null)return;init();
  int oldProgram=GL11.glGetInteger(GL20.GL_CURRENT_PROGRAM),oldVao=GL11.glGetInteger(GL30.GL_VERTEX_ARRAY_BINDING),oldBuffer=GL11.glGetInteger(GL15.GL_ARRAY_BUFFER_BINDING),active=GL11.glGetInteger(GL13.GL_ACTIVE_TEXTURE);
  GL13.glActiveTexture(GL13.GL_TEXTURE0);int oldTexture=GL11.glGetInteger(GL11.GL_TEXTURE_BINDING_2D),oldSampler=GL11.glGetInteger(GL33.GL_SAMPLER_BINDING);
  int unpack=GL11.glGetInteger(GL21.GL_PIXEL_UNPACK_BUFFER_BINDING),alignment=GL11.glGetInteger(GL11.GL_UNPACK_ALIGNMENT),row=GL11.glGetInteger(GL11.GL_UNPACK_ROW_LENGTH),skipX=GL11.glGetInteger(GL11.GL_UNPACK_SKIP_PIXELS),skipY=GL11.glGetInteger(GL11.GL_UNPACK_SKIP_ROWS);
  GL11.glPushAttrib(GL11.GL_ENABLE_BIT|GL11.GL_COLOR_BUFFER_BIT|GL11.GL_DEPTH_BUFFER_BIT);
  try{
   GL11.glEnable(GL11.GL_DEPTH_TEST);GL11.glDepthFunc(GL11.GL_LEQUAL);GL11.glDepthMask(false);GL11.glDisable(GL11.GL_CULL_FACE);GL11.glDisable(GL11.GL_ALPHA_TEST);
   GL11.glEnable(GL11.GL_BLEND);GL11.glBlendFunc(GL11.GL_SRC_ALPHA,GL11.GL_ONE_MINUS_SRC_ALPHA);
   GL33.glBindSampler(0,0);GL15.glBindBuffer(GL21.GL_PIXEL_UNPACK_BUFFER,0);GL11.glPixelStorei(GL11.GL_UNPACK_ALIGNMENT,1);GL11.glPixelStorei(GL11.GL_UNPACK_ROW_LENGTH,0);GL11.glPixelStorei(GL11.GL_UNPACK_SKIP_PIXELS,0);GL11.glPixelStorei(GL11.GL_UNPACK_SKIP_ROWS,0);
   GL20.glUseProgram(program);GL30.glBindVertexArray(vao);GL15.glBindBuffer(GL15.GL_ARRAY_BUFFER,vbo);
   GL20.glEnableVertexAttribArray(0);GL20.glEnableVertexAttribArray(1);GL20.glVertexAttribPointer(0,2,GL11.GL_FLOAT,false,16,0L);GL20.glVertexAttribPointer(1,2,GL11.GL_FLOAT,false,16,8L);
   GL20.glUniform2f(GL20.glGetUniformLocation(program,"viewport"),frame.width,frame.height);GL20.glUniform1i(GL20.glGetUniformLocation(program,"image"),0);
   GL20.glUniform1f(GL20.glGetUniformLocation(program,"light"),frame.light);GL20.glUniform1f(GL20.glGetUniformLocation(program,"alpha"),frame.alpha);
   if(renderedQuads!=frame.quads){var next=new LinkedHashMap<IsoTerrainCache.Key,List<Quad>>();for(Quad q:frame.quads)next.computeIfAbsent(q.key,k->new ArrayList<>()).add(q);groups=next;renderedQuads=frame.quads;}
   int uploads=0;
   for(var entry:groups.entrySet()){
    Integer texture=textures.get(entry.getKey());
    if(texture==null){var pixels=cache.image(entry.getKey());if(pixels==null||uploads>=2)continue;uploads++;
     texture=GL11.glGenTextures();GL11.glBindTexture(GL11.GL_TEXTURE_2D,texture);GL11.glTexParameteri(GL11.GL_TEXTURE_2D,GL11.GL_TEXTURE_MIN_FILTER,GL11.GL_LINEAR);GL11.glTexParameteri(GL11.GL_TEXTURE_2D,GL11.GL_TEXTURE_MAG_FILTER,GL11.GL_LINEAR);GL11.glTexParameteri(GL11.GL_TEXTURE_2D,GL11.GL_TEXTURE_WRAP_S,GL12.GL_CLAMP_TO_EDGE);GL11.glTexParameteri(GL11.GL_TEXTURE_2D,GL11.GL_TEXTURE_WRAP_T,GL12.GL_CLAMP_TO_EDGE);
     upload.clear();upload.put(pixels.rgba()).flip();GL11.glTexImage2D(GL11.GL_TEXTURE_2D,0,GL11.GL_RGBA8,IsoTerrainCache.PIXELS,IsoTerrainCache.PIXELS,0,GL11.GL_RGBA,GL11.GL_UNSIGNED_BYTE,upload);textures.put(entry.getKey(),texture);
     while(textures.size()>MAX_GPU_TILES){var oldest=textures.keySet().iterator().next();GL11.glDeleteTextures(textures.remove(oldest));}
     gpuTiles=textures.size();
    }
    GL11.glBindTexture(GL11.GL_TEXTURE_2D,texture);var vertices=scratch;vertices.clear();
    for(Quad q:entry.getValue()){
     vertex(vertices,frame,q.x0,q.y0,q.u0,q.v0);vertex(vertices,frame,q.x1,q.y0,q.u1,q.v0);vertex(vertices,frame,q.x1,q.y1,q.u1,q.v1);
     vertex(vertices,frame,q.x0,q.y0,q.u0,q.v0);vertex(vertices,frame,q.x1,q.y1,q.u1,q.v1);vertex(vertices,frame,q.x0,q.y1,q.u0,q.v1);
    }
    vertices.flip();GL15.glBufferData(GL15.GL_ARRAY_BUFFER,vertices,GL15.GL_STREAM_DRAW);GL11.glDrawArrays(GL11.GL_TRIANGLES,0,vertices.remaining()/4);
   }
   if(uploads>0)resident=Set.copyOf(textures.keySet());
  }finally{
   GL30.glBindVertexArray(oldVao);GL15.glBindBuffer(GL15.GL_ARRAY_BUFFER,oldBuffer);GL20.glUseProgram(oldProgram);GL11.glBindTexture(GL11.GL_TEXTURE_2D,oldTexture);GL33.glBindSampler(0,oldSampler);GL13.glActiveTexture(active);GL11.glPopAttrib();
   GL15.glBindBuffer(GL21.GL_PIXEL_UNPACK_BUFFER,unpack);GL11.glPixelStorei(GL11.GL_UNPACK_ALIGNMENT,alignment);GL11.glPixelStorei(GL11.GL_UNPACK_ROW_LENGTH,row);GL11.glPixelStorei(GL11.GL_UNPACK_SKIP_PIXELS,skipX);GL11.glPixelStorei(GL11.GL_UNPACK_SKIP_ROWS,skipY);
   zombie.core.textures.Texture.lastTextureID=-1;SpriteRenderer.ringBuffer.restoreBoundTextures=true;SpriteRenderer.ringBuffer.restoreVbos=true;
  }
 }
 private static final class Drawer extends TextureDraw.GenericDrawer {
  private final Frame frame;private final long epoch;Drawer(Frame f){frame=f;epoch=generation;}
  public void render(){try{if(!failed&&epoch==generation)draw(frame);}catch(Throwable error){failed=true;AircraftRender.failure("Java isometric ground",error);}}
 }
}
