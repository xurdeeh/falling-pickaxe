shader_type canvas_item;
render_mode unshaded;
uniform float local_time = 0.0;
uniform float opening = 0.0;
uniform float presence = 0.0;
uniform float mirror = 1.0;
void fragment() {
	vec2 uv=(floor(UV*88.0)+0.5)/88.0;
	vec2 p=(uv*2.0-1.0);
	p.x+=.025*sin(p.y*8.0+local_time*5.0)*opening;
	p.y+=p.x*.22*mirror;
	vec2 n=vec2(p.x/(.78*max(opening,.05)), p.y/(.35*max(opening,.06)));
	float theta=atan(n.y,n.x);
	float r=length(n);
	float rough=.049*cos(theta*6.+.5)+.028*sin(theta*11.-local_time*4.0)+.017*sin(theta*18.0);
	float d=r-1.0+rough;
	float halo=exp(-abs(d)*6.0);
	float fill=1.0-smoothstep(-.02,.04,d);
	float rim=1.0-smoothstep(.04,.16,abs(d));
	float inner=1.0-smoothstep(.02,.085,abs(d+.13));
	float loop=fract(theta/6.2831853*3.*mirror+r*.95-local_time*.48);
	float thread=exp(-abs(loop-.56)*14.)*smoothstep(.15,.80,r);
	// The game's own violet-teal mineral supplies the facets inside the gate.
	vec2 suv=fract(n*.28+vec2(.5+local_time*.06,.49-local_time*.03));
	vec3 stone=texture(TEXTURE,suv).rgb;
	vec3 ink=mix(vec3(.085,.035,.16),stone*.68+vec3(.11,.055,.18),.76);
	ink=mix(ink,vec3(.63,.29,.95),thread*.69);
	float hot=.5+.5*cos(theta*3.*mirror-.75+local_time*2.);
	vec3 rimc=mix(vec3(.58,.235,.98),vec3(.98,.85,1.),smoothstep(.2,.8,hot));
	vec3 col=mix(vec3(.62,.27,.92),ink,fill);
	col=mix(col,rimc,rim*.92);
	col=mix(col,vec3(.94,.80,1.),inner*.80);
	float alpha=max(max(fill*.94,rim),halo*.49)*presence;
	COLOR=vec4(col,alpha);
}