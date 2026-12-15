#version 330
in vec2 texCoords;
uniform sampler2D Texture0;
uniform vec3 TintColour;
uniform float Alpha = 1.0;
out vec4 fragColor;
void main() {
    vec4 lamp=texture(Texture0,texCoords);
    if(lamp.a<0.01)discard;
    fragColor=vec4(lamp.rgb*TintColour*1.25,lamp.a*Alpha);
}
