#version 330
// Safety/service decals: cut out unused source pixels; never draw a rectangular backing.
in vec2 texCoords;
in vec3 vertNormal;
uniform sampler2D Texture;
uniform float Alpha = 1.0;
// Native non-vehicle binding keeps each leaf's own model texture.
uniform vec3 AmbientColour;
uniform vec3 TintColour;
uniform vec3 Light0Direction,Light1Direction,Light2Direction,Light3Direction,Light4Direction;
uniform vec3 Light0Colour,Light1Colour,Light2Colour,Light3Colour,Light4Colour;
out vec4 fragColor;
float diffuse(vec3 n,vec3 d) { return max(dot(n,d/max(length(d),0.0001)),0.0); }
in float isoBrightness;
void main() {
    vec3 n=normalize(vertNormal);
    vec3 light=AmbientColour + Light0Colour*diffuse(n,Light0Direction)
        + Light1Colour*diffuse(n,Light1Direction) + Light2Colour*diffuse(n,Light2Direction)
        + Light3Colour*diffuse(n,Light3Direction) + Light4Colour*diffuse(n,Light4Direction);
    vec4 atlas=texture(Texture,texCoords);
    if (atlas.a < 0.5) discard;
    vec3 rgb=atlas.rgb;
    fragColor=vec4(rgb*clamp(light,0.0,1.0)*TintColour,Alpha);
    fragColor.rgb *= isoBrightness;
}
