#version 330
in vec2 texCoords;
uniform sampler2D Texture;
uniform vec3 TintColour;
uniform float Alpha = 1.0;
out vec4 fragColor;
void main() {
 vec4 flame=texture(Texture,texCoords);
 float opacity=flame.a*Alpha;
 if(opacity<.003) discard;
 // Self-lit source palette; texture carries continuous side/tip falloff and
 // downstream flow. Ordinary alpha blending is also the no-Bridge fallback.
 vec3 colour=flame.rgb*max(TintColour,vec3(.85));
 colour*=1.0+.3*smoothstep(.02,.25,flame.a);
 fragColor=vec4(colour,opacity);
}
