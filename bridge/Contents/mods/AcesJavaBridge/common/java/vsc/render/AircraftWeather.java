package vsc.render;
/** Local render weather only: never changes shared climate, saves or another client's weather. */
public final class AircraftWeather {
 private AircraftWeather(){}
 /** Installed Viewpoint cloud_shape.glsl defines CLOUD_BASE=600 and tallest cloud=2800m. */
 public static float precipitation(double altitude){
  if(!Double.isFinite(altitude))return 1;
  double t=Math.max(0,Math.min(1,(altitude-3400)/200));return (float)(1-t*t*(3-2*t));
 }
 public static void apply(Object scene){
  if(!AircraftTemporal.active(scene))return;
  CannonView.Camera camera=CannonView.scene(scene);if(camera==null)return;
  float amount=precipitation(CannonView.height(scene));if(amount>=1)return;
  AircraftRender.put(scene,"rain",AircraftRender.number(scene,"rain")*amount);
  AircraftRender.put(scene,"snow",AircraftRender.number(scene,"snow")*amount);
 }
}
