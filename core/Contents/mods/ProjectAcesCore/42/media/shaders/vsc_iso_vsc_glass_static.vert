#version 330
// Native X static layout: position=0, normal=1, UV=2; finite mesh bounds for Viewpoint.
layout(location=0) in vec3 vertex;
layout(location=1) in vec3 normal;
layout(location=2) in vec2 uv;
uniform mat4 ModelViewProjection;
uniform mat4 transform;
uniform float targetDepth = 0.5;
out vec2 texCoords;
out vec3 vertNormal;
out vec3 toEye;
out float isoBrightness;
void main() {
    mat4 isoMatrix=transform;
    isoBrightness=clamp(length(transform[2].xyz)/max(length(transform[1].xyz),0.000001),0.04,1.0);
    isoMatrix[2].xyz /= isoBrightness;
    texCoords=uv;
    vertNormal=(isoMatrix*vec4(normal,0.0)).xyz;
    vec4 p=ModelViewProjection*isoMatrix*vec4(vertex,1.0);
    mat4 inv=inverse(ModelViewProjection);
    vec2 ndc=p.xy/p.w;
    vec4 nearPoint=inv*vec4(ndc,-1.0,1.0);
    vec4 farPoint=inv*vec4(ndc,1.0,1.0);
    toEye=nearPoint.xyz/nearPoint.w-farPoint.xyz/farPoint.w;
    p.z += (targetDepth-0.5)*2.0;
    gl_Position=p;
}
