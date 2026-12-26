shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Emissive beam/laser cylinder (local Y = beam axis).
uniform vec4 color : source_color = vec4(0.5, 0.85, 1.0, 1.0);
uniform float fade = 1.0;
uniform float intensity = 2.0;

void fragment() {
	float edge = abs(sin(UV.x * 3.14159265));
	float a = (0.45 + 0.55 * edge) * fade * color.a;
	ALBEDO = color.rgb * intensity * (0.7 + edge * 0.8);
	ALPHA = clamp(a, 0.0, 1.0);
}
