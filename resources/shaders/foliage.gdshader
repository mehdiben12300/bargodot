// Leaves whose cut-out lives in a separate black/white opacity map
// (StandardMaterial3D only reads alpha from the albedo texture itself).
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D opacity_texture : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.7;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.5;

void fragment() {
	ALBEDO = albedo_color.rgb * texture(albedo_texture, UV).rgb;
	ROUGHNESS = roughness;
	if (use_normal) {
		NORMAL_MAP = texture(normal_texture, UV).rgb;
	}
	ALPHA = texture(opacity_texture, UV).r;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	// Thin leaves let some light through.
	BACKLIGHT = albedo_color.rgb * 0.25;
}
