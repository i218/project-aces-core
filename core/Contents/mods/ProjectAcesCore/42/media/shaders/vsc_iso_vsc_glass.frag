#version 330
// Independent glass material; no TextureRust means PZ binds this model's Texture.
in vec2 texCoords;
in vec3 vertNormal;
in vec3 toEye;
uniform sampler2D Texture;
uniform float Alpha = 1.0;
uniform vec3 AmbientColour;
uniform vec3 TintColour;
uniform vec3 Light0Direction,Light1Direction,Light2Direction,Light3Direction,Light4Direction;
uniform vec3 Light0Colour,Light1Colour,Light2Colour,Light3Colour,Light4Colour;
out vec4 fragColor;
vec3 highlight(vec3 n,vec3 v,vec3 d,vec3 c) {
    vec3 l=d/max(length(d),0.0001);
    vec3 h=l+v;h/=max(length(h),0.0001);
    return c*pow(max(abs(dot(n,h)),0.0),96.0)*0.3;
}
in float isoBrightness;
void main() {
    vec4 glass=texture(Texture,texCoords);
    vec3 n=normalize(vertNormal),v=normalize(toEye);
    float fresnel=pow(1.0-clamp(abs(dot(n,v)),0.0,1.0),5.0);
    vec3 colour=glass.rgb*clamp(AmbientColour,0.0,1.0);
    colour+=vec3(0.18,0.24,0.3)*fresnel;
    colour+=highlight(n,v,Light0Direction,Light0Colour)+highlight(n,v,Light1Direction,Light1Colour)
        +highlight(n,v,Light2Direction,Light2Colour)+highlight(n,v,Light3Direction,Light3Colour)
        +highlight(n,v,Light4Direction,Light4Colour);
    fragColor=vec4(clamp(colour,0.0,1.0)*TintColour,
        (glass.a+(1.0-glass.a)*0.25*fresnel)*Alpha);
    fragColor.rgb *= isoBrightness;
}
