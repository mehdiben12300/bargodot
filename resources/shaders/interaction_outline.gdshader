// Inverted-hull outline drawn as a material_overlay on the looked-at object.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 outline_color : source_color = vec4(1.0, 0.82, 0.45, 1.0);
// Thickness in metres (approx.; scaled with the object).
uniform float thickness = 0.008;

void vertex() {
	VERTEX += normalize(NORMAL) * thickness;
}

void fragment() {
	// Gentle pulse so it reads as "you can use this".
	float pulse = 0.8 + 0.2 * sin(TIME * 4.0);
	ALBEDO = outline_color.rgb * pulse;
}
