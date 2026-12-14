extends Node3D

# Prototype 3D tactile : personnage droit, course vers l'avant, trois voies.
# Le modèle humain est provisoire ; le personnage final sera importé en GLB.
const LANES := [-2.0, 0.0, 2.0]
const RUN_SPEED := 13.0
const SPAWN_Z := -34.0
const SWIPE_MIN := 35.0
const SUPABASE_URL := "https://ivmqfksynkbwhlmyfpxe.supabase.co"
const SUPABASE_PUBLISHABLE_KEY := "sb_publishable_NuT4Kdvt8C-g2-StSM7Ueg_jP9f4T6E"

var lane := 1
var touch_origin := Vector2.ZERO
var player: Node3D
var player_visual: Node3D
var left_leg: MeshInstance3D
var right_leg: MeshInstance3D
var left_arm: MeshInstance3D
var right_arm: MeshInstance3D
var elapsed := 0.0
var spawn_clock := 0.0
var score := 0
var game_over := false
var game_started := false
var menu_layer: CanvasLayer
var menu_panel: VBoxContainer
var selected_character := "Sprinter"
var jump_time := 0.0
var slide_time := 0.0
var objects: Array[Node3D] = []
var hud: Label
var leaderboard_request: HTTPRequest
var leaderboard_label: Label
var auth_request: HTTPRequest
var score_request: HTTPRequest
var auth_flow := ""
var access_token := ""
var refresh_token := ""
var player_username := ""
var pending_score: Dictionary = {}
var auth_config := ConfigFile.new()

func _ready() -> void:
	_build_world()
	_build_player()
	_build_hud()
	_build_menu()
	leaderboard_request = HTTPRequest.new()
	leaderboard_request.timeout = 12.0
	leaderboard_request.request_completed.connect(_on_leaderboard_request_completed)
	add_child(leaderboard_request)
	auth_request = HTTPRequest.new()
	auth_request.timeout = 15.0
	auth_request.request_completed.connect(_on_auth_request_completed)
	add_child(auth_request)
	score_request = HTTPRequest.new()
	score_request.timeout = 15.0
	score_request.request_completed.connect(_on_score_request_completed)
	add_child(score_request)
	_load_or_create_player_session()

func _load_or_create_player_session() -> void:
	var load_error := auth_config.load("user://fruit_run_auth.cfg")
	if load_error == OK:
		refresh_token = str(auth_config.get_value("auth", "refresh_token", ""))
		player_username = str(auth_config.get_value("auth", "username", ""))
	if refresh_token != "":
		_request_auth("refresh")
	else:
		_request_auth("signup")

func _request_auth(flow: String) -> void:
	if auth_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	auth_flow = flow
	var endpoint := SUPABASE_URL + "/auth/v1/signup"
	var payload := "{}"
	if flow == "refresh":
		endpoint = SUPABASE_URL + "/auth/v1/token?grant_type=refresh_token"
		payload = JSON.stringify({"refresh_token": refresh_token})
	var headers := PackedStringArray(["apikey: " + SUPABASE_PUBLISHABLE_KEY, "Content-Type: application/json"])
	var err := auth_request.request(endpoint, headers, HTTPClient.METHOD_POST, payload)
	if err != OK:
		print("FRUIT RUN auth request could not start: ", err)

func _on_auth_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		if auth_flow == "refresh":
			refresh_token = ""
			_request_auth("signup")
		else:
			print("FRUIT RUN sign-in unavailable. Check anonymous sign-ins in Supabase. HTTP ", response_code)
			if not pending_score.is_empty():
				hud.text = "SCORE NON ENREGISTRÉ\nConnexion indisponible. Réessaie plus tard."
		return
	var response: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not response is Dictionary or not response.has("access_token"):
		print("FRUIT RUN auth response missing access token")
		return
	access_token = str(response.get("access_token", ""))
	refresh_token = str(response.get("refresh_token", ""))
	var user_data: Dictionary = response.get("user", {})
	var user_id := str(user_data.get("id", ""))
	if player_username == "" and user_id.length() >= 6:
		player_username = "Joueur" + user_id.substr(0, 6)
	if not pending_score.is_empty():
		pending_score["username"] = player_username
	auth_config.set_value("auth", "refresh_token", refresh_token)
	auth_config.set_value("auth", "username", player_username)
	auth_config.save("user://fruit_run_auth.cfg")
	if not pending_score.is_empty():
		_submit_pending_score()

func _submit_pending_score() -> void:
	if pending_score.is_empty() or access_token == "":
		return
	if score_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var headers := PackedStringArray(["apikey: " + SUPABASE_PUBLISHABLE_KEY, "Authorization: Bearer " + access_token, "Content-Type: application/json"])
	var err := score_request.request(SUPABASE_URL + "/functions/v1/submit-score", headers, HTTPClient.METHOD_POST, JSON.stringify(pending_score))
	if err != OK:
		print("FRUIT RUN score request could not start: ", err)

func _on_score_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		pending_score.clear()
		print("FRUIT RUN score synchronized")
		if is_instance_valid(hud) and game_over:
			hud.text += "\nScore synchronisé au classement !"
	else:
		print("FRUIT RUN score sync failed: HTTP ", response_code, " ", body.get_string_from_utf8())
		if is_instance_valid(hud) and game_over:
			hud.text += "\nScore non synchronisé. Vérifie la connexion."

func _build_world() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.78, 0.69)
	env.ambient_light_energy = 0.85
	env.fog_enabled = true
	env.fog_light_color = Color(0.55, 0.72, 0.62)
	env.fog_density = 0.006
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -28, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)

	var camera := Camera3D.new()
	camera.position = Vector3(0, 5.0, 10.5)
	camera.fov = 62
	add_child(camera)
	camera.look_at(Vector3(0, 1.0, -5), Vector3.UP)
	camera.current = true

	_make_box("Jungle path", Vector3(7.2, 0.25, 90), Vector3(0, -0.2, -34), Color(0.25, 0.29, 0.18))
	_make_box("Left jungle ground", Vector3(7.0, 0.32, 90), Vector3(-7.0, -0.28, -34), Color(0.10, 0.23, 0.12))
	_make_box("Right jungle ground", Vector3(7.0, 0.32, 90), Vector3(7.0, -0.28, -34), Color(0.10, 0.23, 0.12))
	for x in [-1.0, 1.0]:
		_make_box("Lane marker", Vector3(0.045, 0.025, 90), Vector3(x, -0.055, -34), Color(0.95, 0.82, 0.43))
	for side in [-1, 1]:
		for i in range(12):
			var z := -float(i) * 7.5
			var tree_x := float(side) * (5.0 + float(i % 3) * 0.5)
			_make_tree(Vector3(tree_x, 0, z))
			_make_rock(Vector3(float(side) * (3.9 + float(i % 2) * 0.35), 0, z - 2.4))
			_make_undergrowth(Vector3(float(side) * (4.0 + float(i % 3) * 0.25), 0, z - 3.8))

func _make_tree(pos: Vector3) -> void:
	_make_cylinder("Tree trunk", 0.32, 3.8, pos + Vector3(0, 1.9, 0), Color(0.25, 0.13, 0.075))
	_make_leaf_cluster(pos + Vector3(0, 3.2, 0), Vector3(1.25, 1.2, 1.05), Color(0.07, 0.30, 0.13))
	_make_leaf_cluster(pos + Vector3(-0.72, 3.55, -0.18), Vector3(0.85, 0.85, 0.8), Color(0.10, 0.39, 0.16))
	_make_leaf_cluster(pos + Vector3(0.68, 3.7, 0.22), Vector3(0.92, 0.9, 0.82), Color(0.13, 0.43, 0.18))
	_make_leaf_cluster(pos + Vector3(0.0, 4.25, 0.0), Vector3(0.78, 0.78, 0.72), Color(0.18, 0.48, 0.20))

func _make_leaf_cluster(pos: Vector3, leaf_scale: Vector3, color: Color) -> void:
	var leaf := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	leaf.mesh = mesh
	leaf.position = pos
	leaf.scale = leaf_scale
	leaf.material_override = _mat(color, 0.0, 0.92)
	add_child(leaf)

func _make_rock(pos: Vector3) -> void:
	var rock := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.55
	mesh.height = 0.85
	rock.mesh = mesh
	rock.position = pos + Vector3(0, 0.25, 0)
	rock.scale = Vector3(1.2, 0.72, 0.9)
	rock.material_override = _mat(Color(0.28, 0.34, 0.27), 0.0, 1.0)
	add_child(rock)

func _make_undergrowth(pos: Vector3) -> void:
	for i in range(3):
		var bush := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.48
		mesh.height = 0.9
		bush.mesh = mesh
		bush.position = pos + Vector3((float(i) - 1.0) * 0.42, 0.38, float(i % 2) * 0.28)
		bush.scale = Vector3(1.0, 0.72, 0.85)
		bush.material_override = _mat(Color(0.08 + float(i) * 0.025, 0.27 + float(i) * 0.035, 0.11), 0.0, 0.95)
		add_child(bush)

func _build_player() -> void:
	player = Node3D.new()
	player.position = Vector3(0, 0, 1.0)
	add_child(player)
	player_visual = Node3D.new()
	player.add_child(player_visual)

	_make_player_part("Combat suit", CapsuleMesh.new(), Vector3(0, 1.25, 0), Vector3(0.72, 1.0, 0.52), Color(0.055, 0.075, 0.095))
	_make_player_part("Head", SphereMesh.new(), Vector3(0, 2.15, -0.03), Vector3(0.55, 0.58, 0.52), Color(0.72, 0.43, 0.25))
	_make_player_part("Hair", SphereMesh.new(), Vector3(0, 2.42, 0.02), Vector3(0.58, 0.30, 0.55), Color(0.08, 0.045, 0.03))
	left_leg = _make_player_part("Left leg", CapsuleMesh.new(), Vector3(-0.22, 0.48, 0), Vector3(0.24, 0.65, 0.25), Color(0.12, 0.16, 0.24))
	right_leg = _make_player_part("Right leg", CapsuleMesh.new(), Vector3(0.22, 0.48, 0), Vector3(0.24, 0.65, 0.25), Color(0.12, 0.16, 0.24))
	left_arm = _make_player_part("Left arm", CapsuleMesh.new(), Vector3(-0.52, 1.35, 0), Vector3(0.19, 0.65, 0.19), Color(0.72, 0.43, 0.25))
	right_arm = _make_player_part("Right arm", CapsuleMesh.new(), Vector3(0.52, 1.35, 0), Vector3(0.19, 0.65, 0.19), Color(0.72, 0.43, 0.25))
	_build_combat_outfit()


func _build_combat_outfit() -> void:
	# Prototype de tenue tactique : silhouette légère pour préserver l'animation.
	var dark := Color(0.035, 0.05, 0.065)
	var armor := Color(0.12, 0.16, 0.19)
	var trim := Color(0.92, 0.55, 0.12)
	var metal := Color(0.30, 0.36, 0.39)

	# Plastron et sangles frontales.
	var chest := BoxMesh.new()
	chest.size = Vector3(0.78, 0.48, 0.16)
	_make_player_part("Tactical chest plate", chest, Vector3(0, 1.48, 0.285), Vector3.ONE, armor)
	var strap_left := BoxMesh.new()
	strap_left.size = Vector3(0.10, 0.62, 0.10)
	_make_player_part("Left vest strap", strap_left, Vector3(-0.23, 1.48, 0.30), Vector3.ONE, dark)
	var strap_right := BoxMesh.new()
	strap_right.size = Vector3(0.10, 0.62, 0.10)
	_make_player_part("Right vest strap", strap_right, Vector3(0.23, 1.48, 0.30), Vector3.ONE, dark)

	# Épaulières et protections des avant-bras.
	_make_player_part("Left shoulder pad", SphereMesh.new(), Vector3(-0.52, 1.67, -0.02), Vector3(0.29, 0.22, 0.27), armor)
	_make_player_part("Right shoulder pad", SphereMesh.new(), Vector3(0.52, 1.67, -0.02), Vector3(0.29, 0.22, 0.27), armor)
	_make_player_part("Left forearm guard", CapsuleMesh.new(), Vector3(-0.57, 1.08, 0.04), Vector3(0.22, 0.38, 0.22), dark)
	_make_player_part("Right forearm guard", CapsuleMesh.new(), Vector3(0.57, 1.08, 0.04), Vector3(0.22, 0.38, 0.22), dark)

	# Ceinture, poches, genouillères et bottes.
	var belt := BoxMesh.new()
	belt.size = Vector3(0.66, 0.13, 0.42)
	_make_player_part("Utility belt", belt, Vector3(0, 0.88, 0), Vector3.ONE, dark)
	var buckle := BoxMesh.new()
	buckle.size = Vector3(0.16, 0.12, 0.045)
	_make_player_part("Amber belt buckle", buckle, Vector3(0, 0.88, 0.23), Vector3.ONE, trim)
	_make_player_part("Left knee pad", SphereMesh.new(), Vector3(-0.22, 0.31, 0.13), Vector3(0.27, 0.20, 0.15), armor)
	_make_player_part("Right knee pad", SphereMesh.new(), Vector3(0.22, 0.31, 0.13), Vector3(0.27, 0.20, 0.15), armor)
	var boot_mesh := BoxMesh.new()
	boot_mesh.size = Vector3(0.32, 0.18, 0.48)
	_make_player_part("Left combat boot", boot_mesh, Vector3(-0.22, 0.10, 0.12), Vector3.ONE, dark)
	_make_player_part("Right combat boot", boot_mesh, Vector3(0.22, 0.10, 0.12), Vector3.ONE, dark)
	_make_player_part("Left boot accent", SphereMesh.new(), Vector3(-0.22, 0.15, 0.31), Vector3(0.18, 0.055, 0.06), trim)
	_make_player_part("Right boot accent", SphereMesh.new(), Vector3(0.22, 0.15, 0.31), Vector3(0.18, 0.055, 0.06), trim)

	# Casque audio et mèches/tresses stylisées conservés autour de la tête.
	_make_player_part("Left headphone", SphereMesh.new(), Vector3(-0.29, 2.14, 0.02), Vector3(0.16, 0.22, 0.18), metal)
	_make_player_part("Right headphone", SphereMesh.new(), Vector3(0.29, 2.14, 0.02), Vector3(0.16, 0.22, 0.18), metal)
	for braid_index in range(4):
		var side := -1.0 if braid_index < 2 else 1.0
		var offset := float(braid_index % 2) * 0.16
		_make_player_part("Braided lock %d" % braid_index, CapsuleMesh.new(), Vector3(side * (0.30 + offset * 0.35), 1.94 - offset * 0.25, 0.08), Vector3(0.075, 0.34, 0.075), Color(0.045, 0.025, 0.02))

func _make_player_part(label: String, mesh: PrimitiveMesh, pos: Vector3, scale_value: Vector3, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.position = pos
	part.scale = scale_value
	part.material_override = _mat(color)
	player_visual.add_child(part)
	return part

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.text = "FRUIT RUN   •   SCORE : 0"
	hud.position = Vector2(18, 18)
	hud.add_theme_font_size_override("font_size", 18)
	hud.add_theme_color_override("font_color", Color.WHITE)
	hud.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	hud.add_theme_constant_override("shadow_offset_x", 2)
	hud.add_theme_constant_override("shadow_offset_y", 2)
	hud.visible = false
	layer.add_child(hud)


func _build_menu() -> void:
	menu_layer = CanvasLayer.new()
	add_child(menu_layer)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.015, 0.055, 0.045, 0.96)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(backdrop)
	_show_main_menu()

func _make_menu_panel(title_text: String, subtitle_text: String) -> void:
	if is_instance_valid(menu_panel):
		menu_panel.queue_free()
	menu_panel = VBoxContainer.new()
	menu_panel.set_anchors_preset(Control.PRESET_CENTER)
	menu_panel.position = Vector2(-165, -250)
	menu_panel.size = Vector2(330, 500)
	menu_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	menu_panel.add_theme_constant_override("separation", 14)
	menu_layer.add_child(menu_panel)
	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(1.0, 0.78, 0.18))
	menu_panel.add_child(title)
	var subtitle := Label.new()
	subtitle.text = subtitle_text
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(0.88, 0.96, 0.90))
	menu_panel.add_child(subtitle)

func _add_menu_button(label_text: String, callback: Callable, is_disabled: bool = false) -> void:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(290, 54)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 18)
	button.disabled = is_disabled
	if callback.is_valid():
		button.pressed.connect(callback)
	menu_panel.add_child(button)

func _show_main_menu() -> void:
	_make_menu_panel("FRUIT RUN", "COURS • RÉCOLTE • COMBATS")
	_add_menu_button("JOUER", _start_run)
	_add_menu_button("PERSONNAGES", _show_character_menu)
	_add_menu_button("RÉCOMPENSE QUOTIDIENNE", _show_daily_menu)
	_add_menu_button("RÉCOMPENSES PUBLICITAIRES", _show_ads_menu)
	_add_menu_button("CLASSEMENT GÉNÉRAL", _show_leaderboard_menu)

func _show_character_menu() -> void:
	_make_menu_panel("PERSONNAGES", "Personnage choisi : " + selected_character)
	_add_menu_button("SPRINTER • DISPONIBLE", func(): _select_character("Sprinter"))
	_add_menu_button("RENARD • DISPONIBLE", func(): _select_character("Renard"))
	_add_menu_button("TIGRE • 10 récompenses", Callable(), true)
	_add_menu_button("DRAGON • 10 récompenses", Callable(), true)
	_add_menu_button("PHÉNIX • 20 récompenses", Callable(), true)
	_add_menu_button("MALIBOU • LÉGENDAIRE", Callable(), true)
	_add_menu_button("RETOUR", _show_main_menu)

func _select_character(character_name: String) -> void:
	selected_character = character_name
	_show_character_menu()

func _show_leaderboard_menu() -> void:
	_make_menu_panel("CLASSEMENT GÉNÉRAL", "TOP 10 DES MEILLEURS COUREURS")
	leaderboard_label = Label.new()
	leaderboard_label.text = "Chargement du classement..."
	leaderboard_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	leaderboard_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	leaderboard_label.add_theme_font_size_override("font_size", 15)
	leaderboard_label.add_theme_color_override("font_color", Color(0.96, 0.97, 0.90))
	leaderboard_label.custom_minimum_size = Vector2(290, 220)
	menu_panel.add_child(leaderboard_label)
	_add_menu_button("ACTUALISER", _refresh_leaderboard)
	_add_menu_button("RETOUR", _show_main_menu)
	_refresh_leaderboard()

func _refresh_leaderboard() -> void:
	if not is_instance_valid(leaderboard_request) or leaderboard_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	if is_instance_valid(leaderboard_label):
		leaderboard_label.text = "Chargement du classement..."
	var endpoint := SUPABASE_URL + "/rest/v1/leaderboard?select=rank,username,best_score,best_distance_m,total_runs&order=rank.asc&limit=10"
	var headers := PackedStringArray(["apikey: " + SUPABASE_PUBLISHABLE_KEY, "Accept: application/json"])
	var error := leaderboard_request.request(endpoint, headers, HTTPClient.METHOD_GET)
	if error != OK and is_instance_valid(leaderboard_label):
		leaderboard_label.text = "Impossible de contacter le classement. Réessaie."

func _on_leaderboard_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not is_instance_valid(leaderboard_label):
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		leaderboard_label.text = "Classement indisponible. Vérifie ta connexion puis actualise."
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not parsed is Array:
		leaderboard_label.text = "Réponse du classement invalide. Réessaie."
		return
	if parsed.is_empty():
		leaderboard_label.text = "Aucun score validé pour le moment.\n\nSois le premier à entrer dans le classement !"
		return
	var lines := PackedStringArray(["TOP 10 FRUIT RUN", ""])
	for entry in parsed:
		var position := int(entry.get("rank", 0))
		var username := str(entry.get("username", "Joueur"))
		var best_score := int(entry.get("best_score", 0))
		lines.append("%d. %s — %d pts" % [position, username, best_score])
	leaderboard_label.text = "\n".join(lines)

func _show_daily_menu() -> void:
	_make_menu_panel("CADEAU QUOTIDIEN", "Une récompense chaque jour de connexion.")
	_add_menu_button("RÉCOMPENSE BIENTÔT DISPONIBLE", Callable(), true)
	_add_menu_button("RETOUR", _show_main_menu)

func _show_ads_menu() -> void:
	_make_menu_panel("RÉCOMPENSES PUBLICITAIRES", "Regarde une publicité volontaire pour gagner des bonus.")
	_add_menu_button("PUBLICITÉS EN COURS D'INTÉGRATION", Callable(), true)
	_add_menu_button("RETOUR", _show_main_menu)

func _start_run() -> void:
	if game_started:
		return
	if access_token == "" and is_instance_valid(auth_request) and auth_request.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		_request_auth("signup")
	game_started = true
	menu_layer.hide()
	hud.visible = true
	_spawn_pattern()

func _process(delta: float) -> void:
	if not game_started or game_over:
		return

	elapsed += delta
	spawn_clock += delta
	jump_time = maxf(0.0, jump_time - delta)
	slide_time = maxf(0.0, slide_time - delta)
	var target_x := LANES[lane]
	player.position.x = move_toward(player.position.x, target_x, delta * 18.0)
	if absf(player.position.x - target_x) < 0.035:
		player.position.x = target_x

	# Le torse reste vertical ; seuls les membres et le bassin animent la course.
	var stride := sin(elapsed * 12.0) * 0.48
	left_leg.rotation.x = stride
	right_leg.rotation.x = -stride
	left_arm.rotation.x = -stride * 0.75
	right_arm.rotation.x = stride * 0.75
	player_visual.position.y = abs(sin(elapsed * 12.0)) * 0.045
	if jump_time > 0.0:
		player_visual.position.y += sin((0.42 - jump_time) / 0.42 * PI) * 1.25
	player_visual.scale.y = 0.72 if slide_time > 0.0 else 1.0

	for item in objects.duplicate():
		item.position.z += RUN_SPEED * delta
		if item.position.z > 4.0:
			objects.erase(item)
			item.queue_free()
			continue

		var close_enough := absf(item.position.z - player.position.z) < 0.85 and absf(item.position.x - player.position.x) < 0.8
		if close_enough:
			if item.is_in_group("fruit"):
				var points := 5 if item.is_in_group("rare_fruit") else 1
				score += points
				hud.text = "FRUIT RUN   •   SCORE : %d" % score
				objects.erase(item)
				item.queue_free()
			elif jump_time <= 0.05 and slide_time <= 0.05:
				_end_run()
				return

	if spawn_clock > 1.15:
		spawn_clock = 0.0
		_spawn_pattern()

func _input(event: InputEvent) -> void:
	if not game_started:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			touch_origin = event.position
		else:
			if game_over:
				_restart_run()
			else:
				_apply_swipe(event.position - touch_origin)
	elif event is InputEventMouseButton:
		if event.pressed:
			touch_origin = event.position
		elif game_over:
			_restart_run()
		else:
			_apply_swipe(event.position - touch_origin)

func _apply_swipe(delta: Vector2) -> void:
	if delta.length() < SWIPE_MIN:
		return
	if absf(delta.x) > absf(delta.y):
		lane = clampi(lane + (1 if delta.x > 0.0 else -1), 0, 2)
	elif delta.y < 0.0:
		jump_time = 0.42
		slide_time = 0.0
	else:
		slide_time = 0.55
		jump_time = 0.0

func _spawn_pattern() -> void:
	var chosen_lane := randi_range(0, 2)
	var roll := randf()
	if roll < 0.68:
		_make_fruit(chosen_lane, roll < 0.09)
	else:
		_make_obstacle(chosen_lane)

func _make_fruit(lane_index: int, rare: bool = false) -> void:
	var fruit := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.42 if not rare else 0.48
	mesh.height = 0.84 if not rare else 0.96
	fruit.mesh = mesh
	fruit.position = Vector3(LANES[lane_index], 1.0, SPAWN_Z)
	if rare:
		fruit.material_override = _glow_mat(Color(1.0, 0.72, 0.08), Color(1.0, 0.48, 0.03))
		fruit.add_to_group("rare_fruit")
	else:
		fruit.material_override = _mat(Color(1.0, 0.18, 0.12), 0.15, 0.22)
	fruit.add_to_group("fruit")
	add_child(fruit)
	objects.append(fruit)

func _make_obstacle(lane_index: int) -> void:
	var obstacle := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.0, 1.0, 0.8)
	obstacle.mesh = mesh
	obstacle.position = Vector3(LANES[lane_index], 0.55, SPAWN_Z)
	obstacle.material_override = _mat(Color(0.36, 0.20, 0.09))
	add_child(obstacle)
	objects.append(obstacle)

func _end_run() -> void:
	game_over = true
	player_visual.scale.y = 1.0
	hud.text = "PARTIE TERMINÉE  •  SCORE : %d\nTouche l'écran pour rejouer." % score
	pending_score = {"score": score, "distance_m": int(elapsed * RUN_SPEED), "coins": 0, "duration_ms": int(elapsed * 1000.0), "username": player_username if player_username != "" else "JoueurTemp"}
	if access_token != "":
		_submit_pending_score()
	else:
		hud.text += "\nConnexion au classement..."

func _restart_run() -> void:
	elapsed = 0.0
	for item in objects:
		item.queue_free()
	objects.clear()
	score = 0
	lane = 1
	player.position = Vector3(0, 0, 1.0)
	player_visual.position = Vector3.ZERO
	player_visual.scale = Vector3.ONE
	jump_time = 0.0
	slide_time = 0.0
	spawn_clock = 0.0
	game_over = false
	hud.text = "FRUIT RUN   •   SCORE : 0"
	_spawn_pattern()

func _make_box(label: String, size_value: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := BoxMesh.new()
	mesh.size = size_value
	node.mesh = mesh
	node.position = pos
	node.material_override = _mat(color)
	add_child(node)
	return node

func _make_cylinder(label: String, radius: float, height_value: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height_value
	node.mesh = mesh
	node.position = pos
	node.material_override = _mat(color)
	add_child(node)
	return node

func _mat(color: Color, metallic_value: float = 0.0, roughness_value: float = 0.8) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic_value
	material.roughness = roughness_value
	return material

func _glow_mat(color: Color, glow: Color) -> StandardMaterial3D:
	var material := _mat(color, 0.25, 0.18)
	material.emission_enabled = true
	material.emission = glow
	material.emission_energy_multiplier = 1.8
	return material
