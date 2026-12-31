shader_type canvas_item;
render_mode unshaded;

// Recover detail of the darkened world within a warm local light pool.
// UI is rendered later on separate canvas layers.
uniform sampler2D world_screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform vec3 ambient = vec3(1.0);

void fragment() {
	vec2 offset = (UV - 0.5) * 2.0;
	float flicker = 0.025 * sin(TIME * 6.6) + 0.016 * sin(TIME * 11.7);
	float strength = 1.0 - smoothstep(0.06, 0.94 + flicker, length(offset));
	float dusk = 1.0 - smoothstep(0.3, 0.95, ambient.g);
	vec3 scene = textureLod(world_screen, SCREEN_UV, 0.0).rgb;
	vec3 albedo = scene / max(ambient, vec3(0.04));
	vec3 warm = albedo * vec3(1.25, 0.86, 0.48) + vec3(0.10, 0.044, 0.012);
	COLOR = vec4(warm, strength * (0.10 + dusk * 0.89));
}
