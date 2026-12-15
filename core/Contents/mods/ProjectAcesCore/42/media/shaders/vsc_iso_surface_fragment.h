in float isoBrightness;
#ifdef VSC_VEHICLE
uniform sampler2D Texture0;
uniform sampler2D TextureRust;
uniform float TextureRustA;
uniform vec4 TexturePainColor = vec4(1.0);
#define VSC_SHEET Texture0
#define VSC_OPACITY TexturePainColor.a
#else
uniform sampler2D Texture;
uniform float Alpha = 1.0;
#define VSC_SHEET Texture
#define VSC_OPACITY Alpha
#endif
in vec2 texCoords;
in vec3 vertNormal;
in vec3 toEye;
uniform vec3 AmbientColour;
uniform vec3 TintColour;
uniform vec3 Light0Direction,Light1Direction,Light2Direction,Light3Direction,Light4Direction;
uniform vec3 Light0Colour,Light1Colour,Light2Colour,Light3Colour,Light4Colour;
out vec4 fragColor;
vec3 safeUnit(vec3 x) { return x/max(length(x),0.000001); }
void light(vec3 n,vec3 v,vec2 material,vec3 direction,vec3 colour,inout vec3 diffuse,inout vec3 specular) {
    vec3 l=safeUnit(direction);
    float facing=max(dot(n,l),0.0);
    diffuse+=colour*facing;
    // Ambient alone never creates a luminous highlight; backside light is rejected.
    float sheen=pow(max(dot(n,safeUnit(l+v)),0.0),material.y);
    specular+=colour*(sheen*facing*material.x*0.5);
}
void main() {
    vec3 n=safeUnit(vertNormal),v=safeUnit(toEye);
    vec2 material=materialResponse(texCoords);
    float variance=max(dot(dFdx(n),dFdx(n)),dot(dFdy(n),dFdy(n)));
    material.y=max(2.0,material.y/(1.0+material.y*variance));
    vec3 diffuse=AmbientColour,specular=vec3(0.0);
    light(n,v,material,Light0Direction,Light0Colour,diffuse,specular);
    light(n,v,material,Light1Direction,Light1Colour,diffuse,specular);
    light(n,v,material,Light2Direction,Light2Colour,diffuse,specular);
    light(n,v,material,Light3Direction,Light3Colour,diffuse,specular);
    light(n,v,material,Light4Direction,Light4Colour,diffuse,specular);
    vec4 atlas=texture(VSC_SHEET,texCoords);
    vec3 rgb=atlas.rgb;

#ifdef VSC_VEHICLE
    vec4 rust=texture(TextureRust,texCoords);
    rgb=mix(rgb,rust.rgb,rust.a*TextureRustA);
    specular*=1.0-rust.a*TextureRustA;
#endif
    fragColor=vec4(clamp(rgb*clamp(diffuse,0.0,1.0)+specular,0.0,1.0)*TintColour,VSC_OPACITY);
    fragColor.rgb *= isoBrightness;
}
