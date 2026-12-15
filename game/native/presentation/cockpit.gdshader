shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// The material maps are anchored to the cabin, including during origin shifts.
// R = oxidation and scoring, GB = tangent normal, A = roughness.
uniform sampler2D alloy : repeat_enable, filter_linear_mipmap;
uniform sampler2D panels : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform float lamps = 1.;
varying vec3 local;
varying vec3 n;
varying vec3 sight;
void vertex(){
	local=VERTEX;
	n=NORMAL;
	sight=(inverse(MODELVIEW_MATRIX)*vec4(0.,0.,0.,1.)).xyz-VERTEX;
}

vec3 pool(vec3 delta, vec3 N, vec3 V, vec3 base, float gloss) {
	vec3 L=normalize(delta);
	float diffuse=max(0.,dot(N,L));
	float spec=pow(max(0.,dot(N,normalize(V+L))),mix(12.,94.,gloss));
	return (base*(.09+diffuse)+spec*gloss*.19*diffuse)/(.16+dot(delta,delta));
}

void fragment(){
	vec3 N=normalize(n);
	vec3 V=normalize(sight);
	if(dot(N,V)<0.) N=-N;
	vec3 weights=pow(abs(N),vec3(6.));
	weights/=dot(weights,vec3(1.));
	vec3 u=local*1.52;
	vec4 x=texture(alloy,u.zy);
	vec4 y=texture(alloy,u.xz);
	vec4 z=texture(alloy,u.xy);
	vec4 wear=x*weights.x+y*weights.y+z*weights.z;
	vec3 bump=vec3(0.,x.b-.5,x.g-.5)*weights.x+vec3(y.g-.5,0.,y.b-.5)*weights.y+vec3(z.gb-.5,0.)*weights.z;
	// Finer machining grain on small fittings, anchored in object space.
	vec4 grain=texture(alloy,(u.zy*weights.x+u.xz*weights.y+u.xy*weights.z)*9.);
	N=normalize(N+bump*.78+(grain.gbg-.5)*.24);
	float gloss=clamp(1.04-wear.a,.12,.95);
	vec3 base=pow(COLOR.rgb,vec3(2.2));
	if(UV.x>0.){
		vec3 paint=texture(panels,UV).rgb;
		base=OUTPUT_IS_SRGB?pow(paint,vec3(2.2)):paint;
	}
	base=base*(.42+.86*wear.r+.23*grain.r)+vec3(.036,.033,.03)*smoothstep(.81,1.,wear.r);
	vec3 p=local+vec3(UV2.x,UV2.y,UV2.y*.535);
	float side=sign(p.x);
	p.x=abs(p.x);
	N.x*=side; V.x*=side;
	vec3 amber=vec3(1.,.385,.081)*lamps;
	// Hooded overhead lamps, recessed panel lamps and aft hatch light.
	// World-space camera elevation follows both pilot head tilt and hull pitch.
	float sky=smoothstep(-.85,.85,-INV_VIEW_MATRIX[2].y);
	vec3 water=vec3(.039,.108,.174)*mix(.13,1.95,sky);
	vec3 lit=base*(vec3(.026,.036,.049)+water*(.38+.35*N.y));
	float ceiling=clamp((.55-p.y)*5.,.04,1.);
	lit+=amber*pool(vec3(.84,.46,clamp(p.z,-.81,.77))-p,N,V,base,gloss)*.24*ceiling;
	lit+=amber*pool(vec3(.5,-.05,-.595)-p,N,V,base,gloss)*.09;
	lit+=amber*pool(vec3(.13,.41,1.08)-p,N,V,base,gloss)*.25;
	// Light spilling through the ports and reflected from the two MFDs.
	lit+=water*.53*pool(vec3(.92,.13,-.94)-p,N,V,base,gloss);
	lit+=vec3(.008,.028,.034)*pool(vec3(.32,-.24,-.56)-p,N,V,base,gloss);
	lit+=vec3(.016,.03,.046)*pow(1.-abs(dot(N,V)),4.)*gloss;
	lit*=mix(1.23,.76,sky);
	// Only the inner tube and indicator bulbs emit. Keep a darker
	// silhouette at the edges of the cylinder behind the diffuser.
	if(COLOR.a<.25) lit=base*.043+amber*vec3(1.,.72,.42)*(.19+1.24*pow(abs(dot(N,V)),2.));
	else if(COLOR.a<.75) lit=base*(.22+.85*abs(dot(N,V)));
	ALBEDO=OUTPUT_IS_SRGB?pow(lit,vec3(.4545)):lit;
}
