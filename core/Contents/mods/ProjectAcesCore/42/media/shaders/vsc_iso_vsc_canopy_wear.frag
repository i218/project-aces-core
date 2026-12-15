#version 330
in vec2 texCoords;
uniform sampler2D Texture;
uniform float Alpha = 1.0;
uniform vec3 AmbientColour;
uniform vec3 TintColour;
out vec4 fragColor;
in float isoBrightness;
void main() {
 vec4 wear=texture(Texture,texCoords);
 if(wear.a<.003) discard;
 fragColor=vec4(wear.rgb*clamp(AmbientColour,0.05,1.0)*TintColour,wear.a*Alpha);
    fragColor.rgb *= isoBrightness;
}
