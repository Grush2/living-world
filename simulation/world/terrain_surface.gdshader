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
uniform bool transitions_enabled = true;
uniform float transition_width : hint_range(3.2, 8.0) = 5.2;
uniform float noise_scale : hint_range(4.0, 64.0) = 22.0;
uniform float boundary_amplitude : hint_range(0.0, 6.0) = 2.4;
uniform float blend_sharpness : hint_range(0.5, 4.0) = 1.4;
uniform float corner_rounding : hint_range(6.4, 12.8) = 11.2;
uniform bool water_animation_enabled = true;
uniform float wave_speed : hint_range(0.0, 0.6) = 0.16;
uniform float wave_amplitude : hint_range(0.0, 2.0) = 0.75;
uniform float wave_scale : hint_range(16.0, 160.0) = 61.0;
uniform float glint_strength : hint_range(0.0, 0.06) = 0.018;
uniform float shallow_intensity : hint_range(0.0, 1.0) = 0.55;
uniform float deep_intensity : hint_range(0.0, 1.0) = 0.85;
uniform float shore_fade : hint_range(0.0, 1.0) = 0.8;
uniform float water_time_override = -1.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

int surface_id(vec4 cell) {
	return int(round(cell.a * 255.0));
}

bool is_water(int id) {
	return id == 7 || id == 8;
}

float hash_cell(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * 0.1031);
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float spatial_noise(vec2 p) {
	vec2 grid = floor(p);
	vec2 f = fract(p);
	vec2 w = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_cell(grid), hash_cell(grid + vec2(1.0, 0.0)), w.x),
		mix(hash_cell(grid + vec2(0.0, 1.0)), hash_cell(grid + vec2(1.0, 1.0)), w.x), w.y);
}

vec3 sample_surface(int id, vec3 base, vec2 tile_uv, vec2 dx, vec2 dy, float wetness) {
	vec3 detail = base;
	vec3 shimmer = vec3(0.0);
	if (water_animation_enabled && is_water(id)) {
		float footprint = max(length(dx), length(dy)) * 256.0;
		float detail_fade = 1.0 - smoothstep(2.0, 9.0, footprint);
		float relief = detail_fade * mix(1.0, smoothstep(0.42, 0.99, wetness), shore_fade);
		if (relief > 0.001) {
			// Целое число циклов на стандартный период TIME Godot (3600 с).
			float clock = water_time_override >= 0.0 ? water_time_override : TIME;
			float phase = clock * (TAU * round(wave_speed * 3600.0) / 3600.0);
			vec2 world = tile_uv * 256.0 / max(wave_scale, 1.0);
			if (id == 7) {
				float intensity = relief * shallow_intensity;
				float broad = sin(TAU * dot(world, vec2(0.84, 0.37)) - phase);
				float ripple = sin(TAU * dot(world, vec2(-0.49, 1.62)) + 2.0 * phase + broad * 0.45);
				vec2 flow = vec2(ripple, broad * 0.42 + ripple * 0.46);
				tile_uv += flow * (intensity * wave_amplitude / 256.0);
				shimmer = vec3(0.66, 0.88, 0.92) * (ripple * 0.36 * intensity * glint_strength);
			} else {
				float intensity = relief * deep_intensity;
				// Локальные гребни без общей оси. Траектория шума замыкается за цикл TIME.
				vec2 orbit = vec2(cos(phase), sin(phase));
				float broad = spatial_noise(world + 0.34 * orbit);
				mat2 rotation = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
				float fine = spatial_noise(rotation * world * 2.3 + vec2(11.0, 37.0) - 0.19 * orbit.yx);
				vec2 flow = (vec2(broad, fine) - 0.5) * 2.0;
				tile_uv += flow * (intensity * wave_amplitude / 256.0);
				float glint_fade = 1.0 - smoothstep(1.5, 6.0, footprint);
				float glint = (mix(broad, fine, 0.38) - 0.5) * 1.7 * glint_fade;
				shimmer = vec3(0.66, 0.88, 0.92) * (glint * intensity * glint_strength);
			}
		}
	}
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
	return mix(base, detail, 0.82) + shimmer;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec2 world = UV * map_pixels;
	vec2 tile_uv = world / 256.0;
	vec2 dx = dFdx(tile_uv);
	vec2 dy = dFdy(tile_uv);
	int center_id = surface_id(base);
	vec3 surface = vec3(0.0);
	bool blended = false;
	vec2 local = mod(world, 32.0);
	vec2 inward = min(local, 32.0 - local);
	float radius = clamp(corner_rounding, 6.4, 12.8);
	float amplitude = min(clamp(boundary_amplitude, 0.0, 3.0), 15.9 - radius);
	if (transitions_enabled && min(inward.x, inward.y) < radius + amplitude) {
		ivec2 maximum_cell = textureSize(TEXTURE, 0) - ivec2(1);
		vec2 noise_at = world / max(noise_scale, 1.0);
		vec2 broad = vec2(spatial_noise(noise_at), spatial_noise(noise_at + vec2(37.0, 91.0)));
		vec2 fine = vec2(spatial_noise(noise_at * 2.9 + 17.0), spatial_noise(noise_at * 2.9 + 51.0));
		vec2 offset = (mix(broad, fine, 0.26) * 2.0 - 1.0) * amplitude;
		vec2 from_center = (world + offset) / 32.0 - 0.5;
		ivec2 lower = ivec2(floor(from_center));
		vec2 f = clamp((fract(from_center) - 0.5) * (16.0 / radius) + 0.5, 0.0, 1.0);
		vec4 cells[4];
		cells[0] = texelFetch(TEXTURE, clamp(lower, ivec2(0), maximum_cell), 0);
		cells[1] = texelFetch(TEXTURE, clamp(lower + ivec2(1, 0), ivec2(0), maximum_cell), 0);
		cells[2] = texelFetch(TEXTURE, clamp(lower + ivec2(0, 1), ivec2(0), maximum_cell), 0);
		cells[3] = texelFetch(TEXTURE, clamp(lower + ivec2(1, 1), ivec2(0), maximum_cell), 0);
		ivec4 ids = ivec4(surface_id(cells[0]), surface_id(cells[1]), surface_id(cells[2]), surface_id(cells[3]));
		if (any(notEqual(ids, ivec4(center_id)))) {
			vec4 votes = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
			// Складываем вклад повторов одного материала до выбора контура.
			for (int i = 0; i < 3; i++) {
				for (int j = i + 1; j < 4; j++) {
					if (ids[i] == ids[j]) {
						votes[i] += votes[j];
						votes[j] = 0.0;
					}
				}
			}
			float strongest = max(max(votes.x, votes.y), max(votes.z, votes.w));
			float width_variation = mix(0.72, 1.24, spatial_noise(noise_at * 1.37 + 69.0));
			float band = clamp(transition_width * width_variation / max(blend_sharpness, 0.5), 1.6, 4.0) / radius;
			vec4 weights = smoothstep(vec4(strongest - band), vec4(strongest), votes) * step(vec4(0.00001), votes);
			weights /= dot(weights, vec4(1.0));
			// Не соединяем диагональные воды или сушу в седловой точке.
			bool water_0 = is_water(ids[0]);
			bool water_1 = is_water(ids[1]);
			bool ambiguous_shore = water_0 != water_1 && water_0 == is_water(ids[3]) && water_1 == is_water(ids[2]);
			float foreign = 0.0;
			for (int i = 0; i < 4; i++) {
				if (is_water(ids[i]) != is_water(center_id)) {
					foreign += weights[i];
				}
			}
			float foreign_limit = ambiguous_shore ? 0.42 : 1.0;
			float attenuation = min(1.0, foreign_limit / max(foreign, 0.001));
			float center_weight = foreign * (1.0 - attenuation);
			float wetness = is_water(center_id) ? 1.0 - foreign * attenuation : foreign * attenuation;
			vec3 mixed = vec3(0.0);
			for (int i = 0; i < 4; i++) {
				float weight = weights[i];
				if (weight > 0.0) {
					if (is_water(ids[i]) != is_water(center_id)) {
						weight *= attenuation;
					}
					if (ids[i] == center_id) {
						center_weight += weight;
					} else {
						mixed += sample_surface(ids[i], cells[i].rgb, tile_uv, dx, dy, wetness) * weight;
					}
				}
			}
			if (center_weight > 0.0) {
				mixed += sample_surface(center_id, base.rgb, tile_uv, dx, dy, wetness) * center_weight;
			}
			surface = mixed;
			blended = true;
		}
	}
	if (!blended) {
		surface = sample_surface(center_id, base.rgb, tile_uv, dx, dy, 1.0);
	}
	COLOR = vec4(surface, 1.0) * tint;
}
