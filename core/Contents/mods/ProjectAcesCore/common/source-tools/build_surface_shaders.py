"""Generic opaque specular includes for stock PZ, no Java or material texture.
Aircraft own only response data; shared light/camera logic stays in Core.
"""
from pathlib import Path
COMMON=Path(__file__).resolve().parents[1];SHADERS=COMMON.parent/'42/media/shaders'

VERT='''#version 330
layout(location=0) in vec3 vertex;
layout(location=1) in vec3 normal;
layout(location=2) in vec2 uv;
uniform mat4 ModelViewProjection;
uniform mat4 transform;
uniform float targetDepth = 0.5;
out vec2 texCoords;
out vec3 vertNormal;
out vec3 toEye;
void main() {
    texCoords=uv;
    vertNormal=transpose(inverse(mat3(transform)))*normal;
    vec4 p=ModelViewProjection*transform*vec4(vertex,1.0);
    // Unproject the camera ray in the SAME space as transform/normals.
    // Works for stock orthographic, UI and perspective Viewpoint projections.
    mat4 inv=inverse(ModelViewProjection);
    vec2 ndc=p.xy/max(abs(p.w),0.000001)*sign(p.w);
    vec4 a=inv*vec4(ndc,-1.0,1.0),b=inv*vec4(ndc,1.0,1.0);
    toEye=a.xyz/a.w-b.xyz/b.w;
    p.z += (targetDepth-0.5)*2.0;
    gl_Position=p;
}
'''

COMMON_FRAG='''in vec2 texCoords;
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
    vec2 material=response(SHEET);
    float variance=max(dot(dFdx(n),dFdx(n)),dot(dFdy(n),dFdy(n)));
    material.y=max(2.0,material.y/(1.0+material.y*variance));
    vec3 diffuse=AmbientColour,specular=vec3(0.0);
    light(n,v,material,Light0Direction,Light0Colour,diffuse,specular);
    light(n,v,material,Light1Direction,Light1Colour,diffuse,specular);
    light(n,v,material,Light2Direction,Light2Colour,diffuse,specular);
    light(n,v,material,Light3Direction,Light3Colour,diffuse,specular);
    light(n,v,material,Light4Direction,Light4Colour,diffuse,specular);
    vec4 atlas=texture(SHEET,texCoords);
    vec3 rgb=atlas.rgb;
    RUST
    fragColor=vec4(clamp(rgb*clamp(diffuse,0.0,1.0)+specular,0.0,1.0)*TintColour,OPACITY);
}
'''

def build():
    uniforms='''#ifdef VSC_VEHICLE
uniform sampler2D Texture0;
uniform sampler2D TextureRust;
uniform float TextureRustA;
uniform vec4 TexturePainColor;
#define VSC_SHEET Texture0
#define VSC_OPACITY TexturePainColor.a
#else
uniform sampler2D Texture;
uniform float Alpha = 1.0;
#define VSC_SHEET Texture
#define VSC_OPACITY Alpha
#endif
'''
    frag=COMMON_FRAG.replace('response(SHEET)','materialResponse(texCoords)').replace('SHEET','VSC_SHEET').replace('OPACITY','VSC_OPACITY')
    frag=frag.replace('RUST','''
#ifdef VSC_VEHICLE
    vec4 rust=texture(TextureRust,texCoords);
    rgb=mix(rgb,rust.rgb,rust.a*TextureRustA);
    specular*=1.0-rust.a*TextureRustA;
#endif''')
    sources={'vsc_surface_vertex':VERT.split('\n',1)[1], 'vsc_surface_fragment':uniforms+frag}
    head,body=sources['vsc_surface_vertex'].split('void main() {',1)
    sources['vsc_iso_surface_vertex']=head+'''out float isoBrightness;
void main() {
    mat4 isoMatrix=transform;
    isoBrightness=clamp(length(transform[2].xyz)/max(length(transform[1].xyz),0.000001),0.04,1.0);
    isoMatrix[2].xyz /= isoBrightness;'''+body.replace('transform','isoMatrix')
    frag=sources['vsc_surface_fragment'].replace('uniform vec4 TexturePainColor;','uniform vec4 TexturePainColor = vec4(1.0);')
    at=frag.rfind('}')
    sources['vsc_iso_surface_fragment']='in float isoBrightness;\n'+frag[:at]+'    fragColor.rgb *= isoBrightness;\n'+frag[at:]
    for name,text in sources.items():
        text='\n'.join(line.rstrip() for line in text.splitlines())+'\n'
        (SHADERS/(name+'.h')).write_text(text,encoding='utf-8',newline='\n')
        # Native ShaderUnit includes the header and links the companion unit.
        (SHADERS/(name+'.glsl')).write_text('#version 330\n// Header-only shared material library.\n',encoding='utf-8',newline='\n')
    print('BUILT shared stock/UI opaque lighting includes; no concrete aircraft data')

if __name__=='__main__':build()
