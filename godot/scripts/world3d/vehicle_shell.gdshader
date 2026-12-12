shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// A decorative surface treatment on previously approved vertex-colored art.
// Coordinates are mesh-local and have no relationship to simulation state.
uniform vec3 bounds_origin;
uniform vec3 bounds_size = vec3(1.0);
uniform vec4 accent : source_color = vec4(0.28, 0.62, 0.62, 1.0);
uniform float damage_grade = 0.0;
uniform float travel_phase = 0.0;
uniform bool ground_contact = false;

varying vec3 local_pos;
varying vec3 local_normal;

float grain(vec3 p) {
	// Cheap deterministic lattice hash; no texture reads or trigonometric noise.
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float field(vec3 p) {
	vec3 cell = floor(p);
	vec3 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	return mix(
		mix(mix(grain(cell), grain(cell + vec3(1, 0, 0)), t.x),
			mix(grain(cell + vec3(0, 1, 0)), grain(cell + vec3(1, 1, 0)), t.x), t.y),
		mix(mix(grain(cell + vec3(0, 0, 1)), grain(cell + vec3(1, 0, 1)), t.x),
			mix(grain(cell + vec3(0, 1, 1)), grain(cell + vec3(1, 1, 1)), t.x), t.y), t.z);
}

void vertex() {
	local_pos = (VERTEX - bounds_origin) / max(bounds_size, vec3(0.001));
	local_normal = NORMAL;
}

void fragment() {
	vec3 p = local_pos;
	vec3 n = abs(normalize(local_normal));
	vec3 paint = COLOR.rgb;
	float broad = field(p * 19.0);
	float fine = field(p * 135.0);
	float luminance = dot(paint, vec3(0.299, 0.587, 0.114));
	float shell = smoothstep(0.09, 0.20, luminance);
	// Broad enamel highlights and small accumulated scuffs in the paint.
	paint *= 0.91 + broad * 0.15 + fine * 0.065;
	float scuff = smoothstep(0.75, 0.92, field(p * vec3(61.0, 140.0, 43.0)));
	paint = mix(paint, vec3(0.34, 0.32, 0.28), scuff * shell * 0.23);
	// Decorative service livery; follows the geometry instead of a screen quad.
	float top = smoothstep(0.40, 0.93, n.y);
	float side = smoothstep(0.42, 0.9, max(n.x, n.z));
	float stripe = smoothstep(0.38, 0.392, p.y) * (1.0 - smoothstep(0.49, 0.50, p.y));
	float crest = smoothstep(0.51, 0.52, p.z) * (1.0 - smoothstep(0.60, 0.61, p.z));
	float livery = min(1.0, stripe * side + crest * top);
	paint = mix(paint, accent.rgb, shell * livery * 0.78);
	// Intentional visual seams on broad faces. These are drawn in surface
	// space and blend out before the dark running gear.
	vec2 uv = (n.y > 0.65) ? p.xz : vec2(p.y, n.x > n.z ? p.z : p.x);
	vec2 panels = fract(uv * vec2(4.0, 5.0) + vec2(0.13, 0.33));
	float seam = 1.0 - smoothstep(0.014, 0.027, min(panels.x, panels.y));
	float edge = smoothstep(0.034, 0.049, min(panels.x, panels.y)) * (1.0 - smoothstep(0.050, 0.069, min(panels.x, panels.y)));
	float distance_to_stud = length(panels - vec2(0.085, 0.085));
	float stud = 1.0 - smoothstep(0.035, 0.044, distance_to_stud);
	paint *= 1.0 + shell * (edge * 0.16 + stud * 0.26 - seam * 0.4) * smoothstep(0.30, 0.53, p.y);
	float bottom_wear = (1.0 - smoothstep(0.08, 0.37, p.y)) * broad;
	paint = mix(paint, vec3(0.33, 0.27, 0.18), bottom_wear * 0.36);
	// The approved mesh has merged wheels/tracks. This is a belt-texture
	// animation across the dark contact band, not a simulated wheel rig.
	if (ground_contact) {
		float contact = (1.0 - smoothstep(0.18, 0.29, p.y)) * (1.0 - shell) * side;
		float treads = smoothstep(0.35, 0.65, sin((p.z * 25.0 - travel_phase) * 6.2831853));
		paint *= 1.0 - contact * (0.10 + treads * 0.23);
	}
	// Public condition is expressed at the same model and position.
	float faded = clamp(damage_grade / 3.0, 0.0, 1.0);
	if (faded > 0.0) {
		float soot = smoothstep(0.31, 0.85, field(p * 8.7));
		paint = mix(paint, vec3(0.075, 0.068, 0.060), soot * faded * 0.68 + faded * 0.19);
	}
	ALBEDO = paint;
	ROUGHNESS = clamp(0.58 + fine * 0.20 + bottom_wear * 0.16 + faded * 0.12, 0.0, 1.0);
	METALLIC = shell * (0.12 + scuff * 0.1) * (1.0 - faded * 0.65);
}
