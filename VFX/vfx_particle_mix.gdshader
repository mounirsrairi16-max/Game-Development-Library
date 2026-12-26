shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// GPUParticles billboard for smoke, dust and blood.  COLOR comes from the
// particle color ramp (fades to alpha 0 at the end of the particle lifetime).
uniform float density = 1.0;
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
	float puff = smoothstep(1.0, 0.15, d);
	puff = puff * puff * (3.0 - 2.0 * puff);
	// cheap procedural billow so puffs are not perfect spheres
	float billow = 0.82 + 0.18 * sin(UV.x * 9.0 + v_col.r * 13.0) * sin(UV.y * 7.0 + v_col.g * 11.0);
	ALBEDO = v_col.rgb;
	ALPHA = clamp(puff * billow * v_col.a * density, 0.0, 1.0);
}
