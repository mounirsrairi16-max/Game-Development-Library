shader_type spatial;
// GDL Fresnel glow shader (Godot 4 reimplementation of Xonotic's additive "glow"
// weapon skin effect: DP_GFX_Q3MAP-style blendFunc add + rgbGen identity).
// Use it on a duplicate of a weapon/player mesh with `render_mode blend_add, unshaded`.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 glow_color : source_color = vec3(0.45, 0.75, 1.0);
uniform float fresnel_power : hint_range(0.5, 8.0) = 2.5;
uniform float intensity : hint_range(0.0, 16.0) = 2.2;
uniform float pulse_speed : hint_range(0.0, 8.0) = 1.6;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.25;

void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndv, fresnel_power);
	float pulse = 1.0 + sin(TIME * pulse_speed) * pulse_amount;
	ALBEDO = glow_color * intensity * pulse;
	ALPHA = clamp(rim * (0.35 + 0.65 * rim), 0.0, 1.0);
}
