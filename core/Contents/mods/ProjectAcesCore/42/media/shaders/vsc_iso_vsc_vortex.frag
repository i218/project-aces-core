#version 330
in vec2 texCoords;
uniform vec3 TintColour;
uniform vec3 AmbientColour;
uniform float Alpha = 1.0;
out vec4 fragColor;
void main() {
 float transverse=1.0-smoothstep(0.1,1.0,abs(texCoords.x*2.0-1.0));
 float longitudinal=smoothstep(0.0,0.12,texCoords.y)*(1.0-smoothstep(0.55,1.0,texCoords.y));
 float wisps=0.76+0.24*sin(texCoords.y*58.0+texCoords.x*4.0);
 float opacity=transverse*longitudinal*wisps*0.15*Alpha;
 if(opacity<0.003) discard;
 fragColor=vec4(vec3(.88,.93,.97)*clamp(AmbientColour+vec3(.12),0.0,1.0)*TintColour,opacity);
}
