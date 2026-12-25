shader_type spatial;
// GDL fullbright shader: replaces Xonotic's `_glow` / `_fullbright` texture stages
// (surfaceparm fullbright, rgbGen identity).  The albedo texture is shown without
// any scene lighting, with optional HDR boost so it feeds Glow in the WorldEnvironment.
render_mode unshaded, cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float energy : hint_range(0.0, 16.0) = 1.6;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = c.rgb * tint * energy;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
}
