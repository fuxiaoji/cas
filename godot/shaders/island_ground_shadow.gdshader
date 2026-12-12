shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float sunlight=.55;
void fragment(){
	ALBEDO=vec3(.042,.091,.125);
	ALPHA=COLOR.a*sunlight;
}
