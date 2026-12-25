shader_type spatial;
// GDL arena grid floor shader: tiling Xonotic environment texture + world-space
// glowing grid lines.  Used by the demo arena floor; reusable for test maps.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.55, 0.58, 0.62);
uniform float tile_size = 4.0;
uniform float normal_scale = 1.0;
uniform vec3 grid_color : source_color = vec3(0.25, 0.65, 1.0);
uniform float grid_size = 2.0;
uniform float grid_width = 0.03;
uniform float grid_energy = 0.9;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz / tile_size;
	vec4 tex = texture(albedo_tex, uv);
	ALBEDO = tex.rgb * tint;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	ROUGHNESS = 0.72;
	METALLIC = 0.15;
	vec2 g = abs(fract(world_pos.xz / grid_size - 0.5) - 0.5) / fwidth(world_pos.xz / grid_size);
	float line = 1.0 - clamp(min(g.x, g.y) - grid_width * 20.0, 0.0, 1.0);
	float dist_fade = clamp(1.0 - length(world_pos.xz - CAMERA_POSITION_WORLD.xz) / 70.0, 0.0, 1.0);
	EMISSION = grid_color * grid_energy * line * dist_fade;
}
