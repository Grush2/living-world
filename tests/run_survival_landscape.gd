extends SceneTree

# Compare the real map on both sides of the divider. No UI or gameplay changes.
const PAINT := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec2 p = SCREEN_UV;
	vec2 d = SCREEN_PIXEL_SIZE * 2.0;
	vec3 raw = textureLod(screen, p, 0.0).rgb;
	vec3 base = textureLod(screen, p, 1.15).rgb;
	vec3 soft = textureLod(screen, p, 2.8).rgb;
	float edge = smoothstep(0.055,0.24,length(textureLod(screen,p+d,1.3).rgb - textureLod(screen,p-d,1.3).rgb));
	float luma = dot(base,vec3(0.299,0.587,0.114));
	float bands = floor(luma*9.0+0.5)/9.0;
	vec3 paint = mix(base,soft,0.26);
	paint = mix(vec3(luma),paint,1.16)+(bands-luma)*0.43;
	paint = mix(paint, vec3(0.06,0.18,0.19),0.19*(1.0-luma));
	paint += vec3(0.08,0.06,0.005)*luma;
	paint *= 1.0 - 0.22 * edge;
	COLOR = vec4(p.x < 0.5 ? raw : paint,1.0);
	if (abs(p.x - 0.5) < SCREEN_PIXEL_SIZE.x) COLOR=vec4(0.95,0.83,0.61,1.0);
}
"""
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.world_seed = 42
	root.add_child(game)
	game.set_process(false)
	game.npc_behavior_system.trace_actions = false
	game.character_renderer.show_early_preview = false
	game.character_renderer.illustrated = true
	var hero: CharacterData = game.player_manager.get_controlled_character(game.local_player.id)
	game.camera_controller._apply_view(2.0,root.get_visible_rect().size*0.5 - hero.position*2.0)
	for child in game.get_children():
		if child is CanvasLayer:
			child.hide()
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var surface := ColorRect.new()
	layer.add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader := Shader.new()
	shader.code = PAINT
	var material := ShaderMaterial.new()
	material.shader = shader
	surface.material = material
	for i in 2:
		var tag := Label.new()
		tag.text = "  Исходная карта  " if i == 0 else "  Проба стилизации  "
		tag.add_theme_font_size_override("font_size",22)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#132620ee")
		style.set_content_margin_all(9)
		style.set_corner_radius_all(8)
		tag.add_theme_stylebox_override("normal",style)
		tag.position = Vector2(18 + i * root.get_visible_rect().size.x * 0.5, 18)
		layer.add_child(tag)
	for i in 8:
		await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	var out := OS.get_cmdline_user_args()[0].path_join("07_landscape.png")
	quit(int(shot.save_png(out) != OK or Image.load_from_file(out).get_data() != shot.get_data()))
