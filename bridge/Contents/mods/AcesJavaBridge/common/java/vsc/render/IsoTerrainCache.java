package vsc.render;

import java.awt.image.BufferedImage;
import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.zip.ZipFile;
import javax.imageio.ImageIO;

/** Independent, bounded visual assets only. Never creates a game square/chunk. */
public final class IsoTerrainCache implements AutoCloseable {
 public static final int PIXELS=256,MAX_TILES=48,MAX_PENDING=16,MAX_SOURCES=8;
 public record Info(Path path,double minX,double minY,double maxX,double maxY,double resolution,int imageWidth,int maxLevel) {
  public double span(int level){double padded=Math.ceil(imageWidth/16.0)*16;double width=Math.max(1,Math.floor(padded/Math.scalb(1,level)));return PIXELS*resolution*padded/width;}
 }
 public record Key(Path path,int level,int x,int y){}
 public record Pixels(byte[] rgba){}
 private final LinkedHashMap<Path,Info> info=new LinkedHashMap<>();
 private final Set<Path> missing=new HashSet<>(),reading=new HashSet<>();
 private final Set<Key> pending=new HashSet<>();
 private final LinkedHashMap<Key,Pixels> images=new LinkedHashMap<>(64,.75f,true);
 private final Set<Key> absent=new LinkedHashSet<>();
 private ExecutorService worker;
 private long generation;
 private synchronized void execute(Runnable work){
  if(worker==null)worker=Executors.newSingleThreadExecutor(r->{Thread t=new Thread(r,"Aces visual terrain");t.setDaemon(true);return t;});
  worker.execute(work);
 }
 public synchronized Info source(Path path){
  Info known=info.get(path);if(known!=null||missing.contains(path)||reading.contains(path))return known;
  if(info.size()+reading.size()>=MAX_SOURCES)return null;
  reading.add(path);long epoch=generation;
  execute(()->{Info result=null;try{result=readInfo(path);}catch(Exception ignored){}
   synchronized(this){if(epoch!=generation)return;reading.remove(path);if(result==null){if(missing.size()>=64)missing.clear();missing.add(path);}else info.put(path,result);}
  });return null;
 }
 public static Info readInfo(Path path)throws IOException{
  try(ZipFile zip=new ZipFile(path.toFile())){
   var entry=zip.getEntry("pyramid.txt");if(entry==null||entry.getSize()>16384)throw new IOException("No visual pyramid metadata");
   String text;try(var in=zip.getInputStream(entry)){text=new String(in.readNBytes(16385),java.nio.charset.StandardCharsets.UTF_8);}
   double[] bounds=null;double resolution=1;int imageWidth=0;int level=0;
   for(String line:text.split("\\R")){
    if(line.startsWith("bounds=")){String[] f=line.substring(7).trim().split("\\s+");if(f.length!=4)throw new IOException("bounds");bounds=new double[4];for(int i=0;i<4;i++)bounds[i]=Double.parseDouble(f[i]);}
    if(line.startsWith("resolution="))resolution=Double.parseDouble(line.substring(11).trim());
    if(line.startsWith("imageSize=")){String[] f=line.substring(10).trim().split("\\s+");if(f.length!=2)throw new IOException("imageSize");imageWidth=Integer.parseInt(f[0]);}
   }
   var entries=zip.entries();while(entries.hasMoreElements()){String n=entries.nextElement().getName();int slash=n.indexOf('/');if(slash>0&&slash<3)try{level=Math.max(level,Integer.parseInt(n.substring(0,slash)));}catch(NumberFormatException ignored){}}
   if(bounds==null||!Double.isFinite(Arrays.stream(bounds).sum()+resolution)||resolution<=0||resolution>1024||bounds[2]<=bounds[0]||bounds[3]<=bounds[1])throw new IOException("Invalid visual pyramid");
   if(imageWidth<=0)imageWidth=(int)Math.ceil((bounds[2]-bounds[0])/resolution);
   if(imageWidth<1||imageWidth>1048576)throw new IOException("Invalid visual image size");
   resolution=(bounds[2]-bounds[0])/imageWidth;
   return new Info(path,bounds[0],bounds[1],bounds[2],bounds[3],resolution,imageWidth,Math.min(level,12));
  }
 }
 public synchronized Pixels image(Key key){return images.get(key);}
 public synchronized void request(Key key){
  if(images.containsKey(key)||pending.contains(key)||absent.contains(key)||pending.size()>=MAX_PENDING)return;
  pending.add(key);long epoch=generation;
  execute(()->{Pixels pixels=null;try{pixels=read(key);}catch(Exception ignored){}
   synchronized(this){if(epoch!=generation)return;pending.remove(key);
    if(pixels==null){if(absent.size()>=256)absent.remove(absent.iterator().next());absent.add(key);}
    else {images.put(key,pixels);while(images.size()>MAX_TILES)images.remove(images.keySet().iterator().next());}
   }
  });
 }
 public static Pixels read(Key key)throws IOException{
  if(key.level<0||key.level>12||Math.abs((long)key.x)>1000000||Math.abs((long)key.y)>1000000)throw new IOException("Invalid visual tile");
  try(ZipFile zip=new ZipFile(key.path.toFile())){
   var entry=zip.getEntry(key.level+"/tile"+key.x+"x"+key.y+".png");
   if(entry==null||entry.getSize()>8*1024*1024)return null;
   BufferedImage image;try(var in=zip.getInputStream(entry);var stream=ImageIO.createImageInputStream(in)){
    var readers=ImageIO.getImageReaders(stream);if(!readers.hasNext())return null;var reader=readers.next();
    try{reader.setInput(stream);int w=reader.getWidth(0),h=reader.getHeight(0);if(w<1||h<1||w>2048||h>2048)throw new IOException("Oversized visual tile");image=reader.read(0);}finally{reader.dispose();}
   }
   byte[] rgba=new byte[PIXELS*PIXELS*4];
   for(int y=0;y<PIXELS;y++)for(int x=0;x<PIXELS;x++){
    int argb=image.getRGB(x*image.getWidth()/PIXELS,y*image.getHeight()/PIXELS),i=(y*PIXELS+x)*4;
    rgba[i]=(byte)(argb>>>16);rgba[i+1]=(byte)(argb>>>8);rgba[i+2]=(byte)argb;rgba[i+3]=(byte)(argb>>>24);
   }
   return new Pixels(rgba);
  }
 }
 public synchronized int cached(){return images.size();}
 public synchronized int pending(){return pending.size()+reading.size();}
 @Override public synchronized void close(){
  generation++;if(worker!=null){worker.shutdownNow();worker=null;}pending.clear();reading.clear();info.clear();missing.clear();images.clear();absent.clear();
 }
}
