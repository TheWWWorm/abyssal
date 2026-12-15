shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D readout : source_color, filter_linear, repeat_disable;

vec3 spread(vec2 uv,vec2 x,vec2 y){
	return (texture(readout,uv+x+y).rgb+texture(readout,uv+x-y).rgb+
		texture(readout,uv-x+y).rgb+texture(readout,uv-x-y).rgb)*.25;
}
void fragment(){
	vec2 p=UV2*2.-1.;
	float circular=COLOR.r;
	// Deflection on a rounded tube. UV is the centre of this face in the
	// shared atlas and GB is its span, so neighbouring tubes never bleed in.
	vec2 span=COLOR.gb;
	vec2 texel=1./vec2(textureSize(readout,0));
	vec2 beam=p*(1.+.065*p.yx*p.yx)*mix(vec2(1.025,1.05),vec2(.995),circular);
	float edge=mix(max(abs(p.x),abs(p.y)),length(p),circular);
	float limit=mix(max(abs(beam.x),abs(beam.y)),length(beam),circular);
	// M.A.I.'s imported video already carries alternating light and dark rows.
	// Give the other tubes the same blue raster and slight horizontal drift.
	bool video=UV.x>.85 && UV.y>.5;
	float sweep_y=beam.y*span.y/texel.y;
	float ripple=sin(sweep_y*.074-TIME*2.)+.4*sin(sweep_y*.21+TIME*3.);
	vec2 uv=UV+.5*span*beam+vec2(texel.x*.58*ripple,0.);
	// Horizontal sweeps soften strokes along the scan direction. Attenuate
	// the raster above the pixel grid's Nyquist frequency at oblique angles.
	float line=uv.y/texel.y/12.8;
	float visible=1.-smoothstep(.31,.53,fwidth(line));
	float phase=6.283185*line;
	float raster=1.-(video?.12:.42)*visible*cos(phase);
	vec2 x=dFdx(uv);
	vec2 y=dFdy(uv);
	vec2 dx=vec2(texel.x,0.);
	vec2 dy=vec2(0.,texel.y);
	vec3 core=texture(readout,uv).rgb*.59+spread(uv,x*.29,y*.29)*.32+
		spread(uv,dx*1.2,dy*.68)*.09;
	vec3 halo=spread(uv,dx*3.1,dy*2.35)*.58+spread(uv,dx*6.8,dy*4.8)*.26+
		texture(readout,uv-dx*5.).rgb*.16;
	if(OUTPUT_IS_SRGB){
		core=pow(core,vec3(2.2));
		halo=pow(halo,vec3(2.2));
	}
	float mask=1.-smoothstep(.976,1.,limit);
	float level=dot(core,vec3(.27,.64,.09));
	float bloom=dot(halo,vec3(.27,.64,.09));
	// A single phosphor, with a warmer separate trace for caution signals.
	vec3 phosphor=mix(vec3(.18,.56,1.),vec3(.76,.9,1.),smoothstep(.14,.72,level));
	vec3 tint=mix(phosphor,vec3(1.,.52,.11),smoothstep(.055,.25,core.r-core.g));
	vec3 emission=tint*(level/(1.+level*.46)*raster+.15*bloom);
	float roll=.5+.5*cos(phase*.075-TIME*1.35);
	float falloff=1.-.19*dot(p,p)-.46*smoothstep(.78,1.,edge);
	vec3 pedestal=vec3(.017,.023,.032)*(.85+.15*roll)*raster;
	vec3 lit=(pedestal+mask*emission)*falloff;
	ALBEDO=OUTPUT_IS_SRGB?pow(lit,vec3(.4545)):lit;
}
