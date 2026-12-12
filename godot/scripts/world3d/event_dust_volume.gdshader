shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

// The cube only bounds the effect. Each pixel samples a three-dimensional
// density field along the actual camera ray, including orthographic cameras.
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float variation = 0.0;
uniform bool glowing_core = false;
uniform int steps : hint_range(8, 28) = 22;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 shade : source_color = vec4(0.27, 0.25, 0.30, 1.0);
uniform vec4 sunlit : source_color = vec4(0.90, 0.76, 0.59, 1.0);
varying vec3 entry;
varying vec3 ray;
varying float entry_z;
varying float depth_per_unit;

void vertex() {
	entry = VERTEX;
	ray = normalize((inverse(MODEL_MATRIX) * vec4(-INV_VIEW_MATRIX[2].xyz, 0.0)).xyz);
	entry_z = (MODELVIEW_MATRIX*vec4(VERTEX,1.0)).z;
	depth_per_unit = max(0.0001,-(MODELVIEW_MATRIX*vec4(ray,0.0)).z);
}

float corner_hash(vec3 at) {
	at=fract(at*vec3(.1031,.1099,.0973));
	at+=dot(at,at.yxz+31.73);
	return fract((at.x+at.y)*at.z);
}

float turbulence(vec3 p) {
	vec3 cell=floor(p);
	vec3 f=fract(p);
	f=f*f*(3.-2.*f);
	vec2 a=vec2(corner_hash(cell),corner_hash(cell+vec3(0,0,1)));
	vec2 b=vec2(corner_hash(cell+vec3(1,0,0)),corner_hash(cell+vec3(1,0,1)));
	vec2 c=vec2(corner_hash(cell+vec3(0,1,0)),corner_hash(cell+vec3(0,1,1)));
	vec2 d=vec2(corner_hash(cell+vec3(1,1,0)),corner_hash(cell+vec3(1,1,1)));
	vec2 depth=mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
	return mix(depth.x,depth.y,f.z);
}

float density(vec3 p) {
	float height = p.y + 0.50;
	vec2 drift = vec2(0.08 + progress*0.16, -0.07) * height;
	vec2 q = p.xz - drift;
	float h = height - (0.18 + 0.27*progress);
	float angle = atan(q.y, q.x + 0.0001);
	float billow = sin(4.0*angle + variation + height*5.0)
			+ 0.44*sin(7.0*angle - variation + height*8.0);
	float breadth = 0.31 + 0.034*billow + 0.030*sin(height*17.0 + variation);
	float body = 1.0 - length(vec3(q.x/breadth, h/(0.30+0.15*progress), q.y/breadth));
	float skirt = 1.0 - length(vec3(q.x/0.44, (height-0.13-progress*0.09)/0.16, q.y/0.41));
	float yaw = variation*0.84;
	vec2 across = mat2(vec2(cos(yaw),sin(yaw)),vec2(-sin(yaw),cos(yaw)))*q;
	vec3 crown = vec3(across.x,height-(0.36+0.31*progress),across.y);
	float left = 1.0-length((crown-vec3(-0.12,-0.02,0.04))*vec3(6.0,6.2,6.5));
	float right = 1.0-length((crown-vec3(0.09,0.07,-0.035))*vec3(5.8,5.1,6.6));
	float front = 1.0-length((crown-vec3(0.03,-0.035,0.135))*vec3(7.4,6.3,7.7));
	vec3 flow=p*7.+vec3(variation,.3-progress*1.7,variation*.53);
	float eddy=turbulence(flow);
	if(steps>12) eddy=mix(eddy,turbulence(flow*2.24),.30);
	float silhouette = max(max(body*0.86,skirt*0.78),max(left,max(right,front)));
	return smoothstep(-.08,.40,silhouette+(eddy-.5)*.49)*(.55+.87*eddy);
}

void fragment() {
	vec3 dir = normalize(ray);
	vec3 safe_ray = mix(max(abs(dir),vec3(0.0001)),-max(abs(dir),vec3(0.0001)),lessThan(dir,vec3(0.0)));
	vec3 bounds = mix(vec3(-0.5),vec3(0.5),greaterThan(dir,vec3(0.0)));
	vec3 far_t = (bounds-entry)/safe_ray;
	float scene_z = textureLod(scene_depth,SCREEN_UV,0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV,scene_z)*2.0-1.0;
#else
	vec3 ndc = vec3(SCREEN_UV*2.0-1.0,scene_z);
#endif
	vec4 opaque = INV_PROJECTION_MATRIX*vec4(ndc,1.0);
	float clear_length = max(0.0,(entry_z-opaque.z/opaque.w)/depth_per_unit);
	float step_len = min(min(min(far_t.x,far_t.y),far_t.z),clear_length)/float(steps);
	float fade = 1.0-smoothstep(0.46,1.0,progress);
	float opacity = 0.0;
	vec3 accum = vec3(0.0);
	for (int i=0;i<28;i++) {
		if (i>=steps || opacity>0.975) { break; }
		vec3 p = entry+dir*(float(i)+0.5)*step_len;
		float d = density(p);
		if (d<0.005) { continue; }
		float lit = clamp(0.46 + dot(p,vec3(-0.60,1.26,0.45))*1.04
				+ 0.47*(d-density(p+vec3(-0.08,0.09,0.045))),0.0,1.0);
		vec3 color = mix(shade.rgb,sunlit.rgb,smoothstep(0.13,0.81,lit));
		if (glowing_core) {
			float fold=turbulence(p*14.+vec3(variation,-progress*3.,0.));
			float ember=(1.-smoothstep(.08,.39,progress))*(1.-smoothstep(.09,.46,length(p-vec3(0.,-.16,0.))));
			color=mix(color,mix(vec3(.98,.23,.025),vec3(1.,.83,.30),smoothstep(.40,.73,fold)),ember*smoothstep(.18,.69,fold));
		}
		float a = (1.0-exp(-d*step_len*9.6*fade))*(1.0-opacity);
		accum += color*a;
		opacity += a;
	}
	if (opacity<0.006) { discard; }
	ALBEDO = accum/max(0.001,opacity);
	ALPHA = opacity;
}
