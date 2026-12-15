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
    vertNormal=transpose(inverse(mat3(isoMatrix)))*normal;
    vec4 p=ModelViewProjection*isoMatrix*vec4(vertex,1.0);
    // Unproject the camera ray in the SAME space as isoMatrix/normals.
    // Works for stock orthographic, UI and perspective Viewpoint projections.
    mat4 inv=inverse(ModelViewProjection);
    vec2 ndc=p.xy/max(abs(p.w),0.000001)*sign(p.w);
    vec4 a=inv*vec4(ndc,-1.0,1.0),b=inv*vec4(ndc,1.0,1.0);
    toEye=a.xyz/a.w-b.xyz/b.w;
    p.z += (targetDepth-0.5)*2.0;
    gl_Position=p;
}
