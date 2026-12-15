shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, blend_add, depth_draw_never;

// Projected symbology is inside the pressure window. Its depth test keeps
// the console, window frame and mullions in front of every stroke.
uniform sampler2D symbols : source_color, filter_nearest, repeat_disable;
void fragment(){
	// The contact viewport matches the projected quad pixel for pixel.
	// Preserve the font's coverage without a second blur on the windscreen.
	ALBEDO=texture(symbols,UV).rgb*vec3(.78,.93,.79);
	ALPHA=.92;
}
