shader_type canvas_item;
render_mode unshaded, blend_mix;
// Approved L without a contour. Only an internal traveling light streak.
uniform float phase_seconds=0.0;
const float PERIOD=1.8;
varying vec3 buff_color;
void vertex() { buff_color=COLOR.rgb; }
void fragment() {
    vec2 p=UV*60.0;
    vec3 src=texture(TEXTURE,UV).rgb;
    float lum=dot(src,vec3(0.299,0.587,0.114));
    float chroma=max(src.r,max(src.g,src.b))-min(src.r,min(src.g,src.b));
    float vein=smoothstep(0.30,0.68,lum)*smoothstep(0.10,0.42,chroma);
    float t=phase_seconds/PERIOD;
    float diag=UV.x+0.64*UV.y;
    float loc=mix(-0.2,1.84,t);
    float distance=abs(diag-loc);
    float b=distance/0.125;
    float c=distance/0.065;
    float bar=exp2(-(b*b)*1.3);
    float core=exp2(-(c*c)*1.3);
    // Fade at the extreme edges, so tile seams and contours never light up.
    float inside=smoothstep(1.0,3.8,min(min(p.x,p.y),min(60.0-p.x,60.0-p.y)));
    float glint=inside*(0.31*bar*(0.5+0.5*vein)+0.52*core);
    vec3 tint=mix(buff_color,vec3(1.0,0.99,0.92),0.78);
    COLOR=vec4(tint,clamp(glint,0.0,0.88));
}
