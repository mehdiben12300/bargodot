shader_type spatial;
// Clothes painted over a Universal Base Character body (see GuestLook).
// Vertex colour masks: r = shirt, g = trousers, b = shoes, a = position along
// the arm (0 shoulder .. 1 wrist) for cutting the sleeves.

uniform sampler2D skin_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_tex : hint_roughness_g, filter_linear_mipmap_anisotropic;
uniform vec4 skin_tint : source_color = vec4(1.0);
uniform vec4 shirt : source_color = vec4(0.9, 0.9, 0.9, 1.0);
uniform vec4 trousers : source_color = vec4(0.15, 0.2, 0.35, 1.0);
uniform vec4 shoes : source_color = vec4(0.06, 0.05, 0.05, 1.0);
uniform bool long_sleeves = true;
// 0 plain, 1 stripes, 2 checks, 3 dots
uniform int pattern = 0;

varying vec4 mask;

void vertex() {
	mask = COLOR;
	// Cloth sits a few millimetres off the skin.
	VERTEX += NORMAL * (0.007 * smoothstep(0.3, 0.7, max(mask.r, mask.g)) + 0.012 * smoothstep(0.3, 0.7, mask.b));
}

float weave(vec2 uv) {
	vec2 g = fract(uv * 900.0);
	return 0.94 + 0.06 * step(0.5, g.x) * step(0.5, g.y);
}

void fragment() {
	vec3 skin = texture(skin_tex, UV).rgb * skin_tint.rgb;
	float cut = long_sleeves ? 0.96 : 0.35;
	float sleeve = 1.0 - smoothstep(cut - 0.01, cut + 0.01, mask.a);
	// Shoes over trousers over the shirt; cut where each mask crosses 0.5.
	float f = smoothstep(0.48, 0.52, mask.b);
	float t = smoothstep(0.48, 0.52, mask.g) * (1.0 - f);
	float s = smoothstep(0.48, 0.52, mask.r) * sleeve * (1.0 - t) * (1.0 - f);
	vec3 top = shirt.rgb;
	if (pattern == 1) {
		top *= 0.75 + 0.25 * step(0.5, fract(UV.y * 60.0));
	} else if (pattern == 2) {
		top *= 0.8 + 0.2 * abs(step(0.5, fract(UV.x * 40.0)) - step(0.5, fract(UV.y * 40.0)));
	} else if (pattern == 3) {
		top = mix(top, vec3(0.95), step(length(fract(UV * 80.0) - 0.5), 0.18) * 0.6);
	}
	vec3 cloth_col = top * s + trousers.rgb * t + shoes.rgb * f;
	float cloth = clamp(s + t + f, 0.0, 1.0);
	ALBEDO = mix(skin, cloth_col * weave(UV), cloth);
	// Fabric hides the muscles: flatten the normal map under the clothes.
	vec3 n = texture(normal_tex, UV).rgb;
	NORMAL_MAP = mix(n, vec3(0.5, 0.5, 1.0), cloth * 0.8);
	ROUGHNESS = mix(texture(rough_tex, UV).g, mix(0.85, 0.45, f), cloth);
	SPECULAR = mix(0.5, 0.25, cloth);
}
