#version 330
// Literal aircraft atlas colours; no car recolouring, reflections or uninstall zones.
in vec2 texCoords;
in vec3 vertNormal;
uniform sampler2D Texture0;
// PZ uses the presence of TextureRust to select its vehicle uniform/binding branch.
uniform sampler2D TextureRust;
uniform float TextureRustA;
uniform vec4 TexturePainColor = vec4(1.0);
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
    vec4 atlas=texture(Texture0,texCoords);
    vec4 rust=texture(TextureRust,texCoords);
    vec3 rgb=mix(atlas.rgb,rust.rgb,rust.a*TextureRustA);
    fragColor=vec4(rgb*clamp(light,0.0,1.0)*TintColour,TexturePainColor.a);
    fragColor.rgb *= isoBrightness;
}
