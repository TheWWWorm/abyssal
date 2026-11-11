shader_type spatial;
// Engine trails (engine_trails.gd): two strands of cavitating water braid
// along each ribbon and drift back through it; the edges stay soft. Like the
// bubbles, the ribbon is unlit and fades with distance itself.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Seconds, measured from the same whole turn as the samples' birth (UV.y).
uniform float clock=0.0;
varying float fade;
varying float power;
varying float distance;
void vertex(){
	fade=COLOR.r;power=COLOR.g;
	distance=length((MODELVIEW_MATRIX*vec4(VERTEX,1.0)).xyz);
}
void fragment(){
	float p=UV.x*2.0-1.0;
	float edge=1.0-smoothstep(.18,1.0,abs(p));
	float curl=sin(UV.y*19.0-clock*3.0)*.37;
	float strand=pow(max(0.0,1.0-abs(p-curl)*2.9),2.0);
	float counter=pow(max(0.0,1.0-abs(p+curl)*3.4),2.0);
	float braid=strand*.7+counter*.45;
	ALBEDO=mix(vec3(.25,.42,.47),vec3(.65,.81,.83),clamp(braid*.65+power*.16,0.0,1.0));
	// Clear of the camera's own lens, and gone into the haze far off.
	ALPHA=edge*(.075+braid*.16)*fade*smoothstep(3.0,8.0,distance)*(1.0-smoothstep(160.0,320.0,distance));
}
