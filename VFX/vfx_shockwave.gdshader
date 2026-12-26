shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Expanding ground/wall ring for explosions.  `progress` is driven 0 -> 1.
uniform vec4 color : source_color = vec4(1.0, 0.68, 0.4, 1.0);
uniform float progress = 0.0;
uniform float thickness = 0.1;
uniform float intensity = 1.7;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	if (d > 1.0) {
		discard;
	}
	float r = progress * 0.9;
	float w = thickness * (0.3 + progress * 0.8);
	float ring = smoothstep(w, 0.0, abs(d - r));
	float fill = smoothstep(1.0, 0.0, d) * smoothstep(0.0, 0.25, r - d);
	float a = (ring * (1.0 - progress) * 1.5 + fill * (1.0 - progress) * 0.3) * color.a;
	ALBEDO = color.rgb * intensity;
	ALPHA = clamp(a, 0.0, 1.0);
}
