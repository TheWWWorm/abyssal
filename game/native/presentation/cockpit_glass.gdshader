shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, blend_add, depth_draw_never;

// A thin curved cover in front of the phosphor. Approximate the broad
// reflection of the ports and the narrow amber work lights in cabin space.
uniform float lamps = 1.;
varying vec3 local;
varying vec3 toward_eye;
varying vec3 surface_normal;
void vertex(){
	local=VERTEX;
	toward_eye=(inverse(MODELVIEW_MATRIX)*vec4(0.,0.,0.,1.)).xyz-VERTEX;
	surface_normal=NORMAL;
}
void fragment(){
	vec2 p=UV*2.-1.;
	float circular=UV2.x;
	float edge=mix(max(abs(p.x),abs(p.y)),length(p),circular);
	vec3 V=normalize(toward_eye);
	vec3 N=normalize(surface_normal);
	if(dot(V,N)<0.) N=-N;
	float fresnel=pow(1.-clamp(dot(N,V),0.,1.),3.);
	vec3 R=reflect(-V,N);
	float sweep=p.y+.25*p.x*sign(local.x)+.62*R.y+.28*abs(R.x);
	float port=1.-smoothstep(-.68,-.46,sweep);
	float water=1.-smoothstep(-.57,.82,sweep);
	float light=abs(sweep+.72+.09*sin(local.x*7.));
	float strip=(1.-smoothstep(.009,.105,light))*(1.-smoothstep(.3,1.,abs(p.x)));
	float rim=smoothstep(.924,.995,edge)*(.3+.7*max(-p.y,0.));
	vec3 tint=vec3(.048,.108,.142)*(water*.105+port*.11+rim*.32+fresnel);
	tint+=vec3(.18,.083,.024)*lamps*(strip*.20+rim*.22);
	ALBEDO=OUTPUT_IS_SRGB?pow(tint,vec3(.4545)):tint;
	ALPHA=.84;
}
