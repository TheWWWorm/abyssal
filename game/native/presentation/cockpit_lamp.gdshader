shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;

// The filament and reflector are opaque geometry underneath this cover.
// UV2.x = ribs along the tube, zero for a smooth indicator jewel.
// UV2.y = 0 for cabin lighting, 1 for an independently powered indicator.
uniform float lamps = 1.;
varying vec3 eye;
varying vec3 normal_local;
void vertex(){
	eye=(inverse(MODELVIEW_MATRIX)*vec4(0.,0.,0.,1.)).xyz-VERTEX;
	normal_local=NORMAL;
}
void fragment(){
	vec3 V=normalize(eye);
	vec3 N=normalize(normal_local);
	vec2 p=UV*2.-1.;
	float along=UV.x*UV2.x;
	float ripple=cos(along*6.283185)*(1.-smoothstep(.2,.52,fwidth(along)));
	bool tube=UV2.x>0.;
	float edge=tube?max(abs(p.y),pow(abs(p.x),5.)):length(p);
	float grazing=1.-abs(dot(N,V));
	float fresnel=.06+.78*pow(clamp(grazing,0.,1.),3.);
	vec3 R=reflect(-V,N);
	// Broad reflections from the ports and the much narrower rail lights.
	float port=smoothstep(.42,.93,abs(R.x))*(1.-smoothstep(.26,.64,abs(R.y)));
	float rail=exp(-85.*abs(R.y-.31+.075*R.z));
	float glint=pow(max(0.,dot(R,normalize(vec3(-.44,.74,.5)))),42.);
	float seam=smoothstep(.86,.99,edge);
	float sheen=exp(-110.*abs(R.z+.22));
	float shine=port*.14+rail*.78+glint+seam*.17+sheen*.54;
	float power=mix(lamps,1.,UV2.y);
	vec3 colour=pow(COLOR.rgb,vec3(2.2));
	vec3 scatter=colour*power*(.32-.27*edge+.075*ripple);
	vec3 reflected=vec3(.39,.66,.85)*(shine+.024+fresnel*.09);
	vec3 lit=scatter+reflected+vec3(.029,.009,.002)*lamps;
	ALBEDO=OUTPUT_IS_SRGB?pow(lit,vec3(.4545)):lit;
	ALPHA=clamp(.32+fresnel*.40+shine*.38+.15*ripple,.18,.9);
}
