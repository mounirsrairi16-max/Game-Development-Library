shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// GPUParticles billboard for sparks, fire, embers and glows.
// The particle process material supplies COLOR (color ramp over lifetime).
uniform float intensity = 1.7;
uniform float softness = 1.0;
varying vec4 v_col;

void vertex() {
	v_col = COLOR;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	if (d > 1.0) {
		discard;
	}
	float core = smoothstep(0.55 * softness, 0.0, d);
	float halo = smoothstep(1.0, 0.0, d);
	float a = (halo * halo * 0.6 + core * core * 0.9) * v_col.a;
	ALBEDO = v_col.rgb * intensity * (0.6 + core * 1.6);
	ALPHA = clamp(a, 0.0, 1.0);
}
