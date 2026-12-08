shader_type canvas_item;
render_mode unshaded;

uniform sampler2D grass : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 map_pixels;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec3 surface = base.rgb;
	if (base.a > 0.5) {
		vec3 detail = texture(grass, UV * map_pixels / 256.0).rgb;
		surface = mix(base.rgb, detail, 0.82);
	}
	COLOR = vec4(surface, 1.0) * tint;
}
