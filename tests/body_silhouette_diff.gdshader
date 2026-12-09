shader_type canvas_item;

uniform sampler2D first_texture : filter_linear, repeat_disable;
uniform sampler2D second_texture : filter_linear, repeat_disable;
uniform vec4 first_rect;
uniform vec4 second_rect;
uniform bool mirrored;
uniform bool silhouette;
uniform float second_weight;

vec4 sample_image(sampler2D source, vec4 area, vec2 point) {
	vec2 uv = (point - area.xy) / area.zw;
	if (mirrored) {
		uv.x = 1.0 - uv.x;
	}
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return vec4(0.0);
	}
	return texture(source, uv);
}

void fragment() {
	vec4 first = sample_image(first_texture, first_rect, UV);
	vec4 second = sample_image(second_texture, second_rect, UV);
	float coverage = mix(first.a, second.a, second_weight);
	vec3 sum = mix(first.rgb * first.a, second.rgb * second.a, second_weight);
	if (silhouette) {
		float delta = smoothstep(0.45, 0.7, first.a) - smoothstep(0.45, 0.7, second.a);
		vec3 tint = delta > 0.0 ? vec3(1.0, 0.40, 0.18) : vec3(0.12, 0.85, 1.0);
		float highlight = abs(delta) * 0.66;
		sum = tint * highlight + sum * (1.0 - highlight);
		coverage = highlight + coverage * (1.0 - highlight);
	}
	COLOR = vec4(sum / max(coverage, 0.00001), coverage);
}
