shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
uniform sampler2D surface_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D readout : source_color, repeat_disable, filter_linear;
uniform bool split = false;
uniform float lamps = 1.;
varying vec3 p;
varying vec3 ray;
varying vec3 normal;
void vertex(){
	p=VERTEX;
	ray=VERTEX-(inverse(MODELVIEW_MATRIX)*vec4(0.,0.,0.,1.)).xyz;
	normal=NORMAL;
}
void fragment(){
	vec2 st=vec2(p.x+p.z,p.y);
	vec4 scuff=texture(surface_map,st*.83);
	vec3 v=normalize(ray);
	vec3 n=normalize(normal+vec3(scuff.gb-.5,0.)*.014);
	vec3 r=reflect(v,n);
	float edge=smoothstep(.71,1.,UV.x);
	float bevel=smoothstep(.958,.985,UV.x)*(1.-smoothstep(.985,1.,UV.x));
	float fresnel=pow(1.-abs(dot(n,v)),2.);
	float dust=smoothstep(.71,.96,scuff.r)*(.015+.13*edge);
	// Same linear amber radiance as the hull window material.
	vec3 amber=vec3(.18,.09,.020)*lamps;
	vec3 light=vec3(.009,.013,.017)+amber*(.59+.47*edge+1.1*bevel);
	// Trace the dashboard in the inner surface. Sample the live CRT atlas.
	vec2 q=p.xy+r.xy*( (-.67-p.z)/max(r.z,.1) );
	vec2 screen=(q-vec2(sign(q.x)*.307,-.307))/vec2(.30,-.146)+.5;
	vec2 atlas=(clamp(screen,vec2(0.),vec2(1.))*vec2(656.,316.)+vec2(step(0.,q.x)*680.,0.))/vec2(2048.,1024.);
	float box=max(abs(screen.x-.5),abs(screen.y-.5));
	vec3 trace=texture(readout,atlas).rgb*(1.-smoothstep(.43,.50,box))*max(normal.z,0.);
	light+=trace*vec3(.16,.78,.36);
	// Amber ceiling strips reflected along the upper shoulders.
	vec2 ceiling=p.xz+r.xz*(.48-p.y)/max(r.y,.05);
	float band=1.-smoothstep(.016,.09,abs(abs(ceiling.x)-.86));
	float tube=band*(1.-smoothstep(.93,1.08,abs(ceiling.y)))*(1.-smoothstep(.16,.26,abs(mod(ceiling.y+.38,.76)-.38)))*smoothstep(.03,.24,r.y);
	light+=amber*tube*1.32;
	float seam=0.;
	if(split && normal.z>.5){
		float joint=abs(p.x);
		seam=1.-smoothstep(.008,.015,joint);
		seam*=smoothstep(.04,.18,length(p.xy));
	}
	light=mix(light+vec3(.28,.22,.16)*dust,vec3(.005,.008,.009),seam);
	ALBEDO=OUTPUT_IS_SRGB?pow(light,vec3(.4545)):light;
	// Reduce internal glare through the forward sightline, particularly
	// at the grazing angles of the long, shallow windscreens.
	float glare=mix(.28,1.,smoothstep(.17,.72,length(v.xy)));
	ALPHA=clamp(.035+glare*(.034+.125*edge+.18*fresnel+.12*bevel+dust+.04*tube*lamps)+.48*seam,.0,.62);
}
