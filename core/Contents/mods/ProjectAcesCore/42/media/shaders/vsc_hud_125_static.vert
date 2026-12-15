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
void main() {
    texCoords=uv;
    vertNormal=(transform*vec4(normal,0.0)).xyz;
    vec4 p=ModelViewProjection*transform*vec4(vertex,1.0);
    p.z += (targetDepth-0.5)*2.0;
    gl_Position=p;
}
