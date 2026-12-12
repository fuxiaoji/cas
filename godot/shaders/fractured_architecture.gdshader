shader_type spatial;
render_mode cull_disabled;
uniform vec4 paint : source_color;
uniform vec3 extent;
uniform float wear;
uniform float variant;
varying vec3 building_pos;

void vertex() {
	building_pos = VERTEX;
}
void fragment() {
	vec2 p = building_pos.xz;
	float axis = mix(p.x / extent.x, p.y / extent.z, .3);
	if (mod(variant, 2.) < 1.) axis = -axis;
	float cells = floor(p.x * 1.1) + floor(p.y * .9) * 7.13;
	float jag = fract(sin(cells + variant) * 3267.17);
	float top = wear > 1.5 ? .14 + axis * .52 : .59 + axis * 1.36;
	float cut = max(.37, top * extent.y + jag * .64);
	if (building_pos.y > cut) discard;
	float edge = smoothstep(cut - .55, cut, building_pos.y) * smoothstep(.35,.85,building_pos.y);
	vec3 masonry = mix(paint.rgb, vec3(.15,.102,.078), edge * .77);
	float dust = 1.0 - smoothstep(.12,.67,length(p / extent.xz));
	masonry = mix(masonry,vec3(.19,.155,.124),dust * (.28 + wear*.12));
	ALBEDO = FRONT_FACING ? masonry : masonry * .52;
	ROUGHNESS = .96;
}
