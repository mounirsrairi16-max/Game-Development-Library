shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Camera-facing additive flash.  `fade` is driven 1 -> 0 by GdlVfx._process.
uniform vec4 color : source_color = vec4(1.0, 0.8, 0.5, 1.0);
uniform float fade = 1.0;
uniform float intensity = 1.35;

void vertex() {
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
	float core = smoothstep(0.32, 0.0, d);
	float halo = smoothstep(1.0, 0.0, d);
	float a = (halo * halo * 0.7 + core * core * 0.55) * fade;
	ALBEDO = color.rgb * intensity * (0.75 + core * 1.1);
	ALPHA = clamp(a * color.a, 0.0, 1.0);
}
