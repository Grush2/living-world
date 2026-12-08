shader_type canvas_item;
render_mode unshaded;

uniform sampler2D grass : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D forest_floor : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dry_ground : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D snow : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D water_shallow : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D water_deep : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 map_pixels;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	int id = int(round(base.a * 255.0));
	vec2 tile_uv = UV * map_pixels / 256.0;
	vec2 dx = dFdx(tile_uv);
	vec2 dy = dFdy(tile_uv);
	vec3 detail = base.rgb;
	switch (id) {
		case 1: detail = textureGrad(grass, tile_uv, dx, dy).rgb; break;
		case 2: detail = textureGrad(forest_floor, tile_uv, dx, dy).rgb; break;
		case 3: detail = textureGrad(dry_ground, tile_uv, dx, dy).rgb; break;
		case 4: detail = textureGrad(sand, tile_uv, dx, dy).rgb; break;
		case 5: detail = textureGrad(rock, tile_uv, dx, dy).rgb; break;
		case 6: detail = textureGrad(snow, tile_uv, dx, dy).rgb; break;
		case 7: detail = textureGrad(water_shallow, tile_uv, dx, dy).rgb; break;
		case 8: detail = textureGrad(water_deep, tile_uv, dx, dy).rgb; break;
	}
	vec3 surface = mix(base.rgb, detail, 0.82);
	COLOR = vec4(surface, 1.0) * tint;
}
