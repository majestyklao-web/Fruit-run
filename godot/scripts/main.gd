extends Node3D

# Première base 3D jouable : géométrie provisoire, sans modèle final.
# Les contrôles définitifs restent 100 % tactiles.
const LANES := [-2.0, 0.0, 2.0]
const RUN_SPEED := 13.0
const SPAWN_Z := -34.0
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
var objects: Array[Node3D] = []
var hud: Label

func _ready() -> void:
	_build_world()
	_build_player()
	_build_hud()
	_spawn_pattern()

func _build_world() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.78, 0.69)
	env.ambient_light_energy = 0.75
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -28, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)

	var camera := Camera3D.new()
	camera.position = Vector3(0, 5.0, 10.5)
	camera.look_at(Vector3(0, 1.0, -5), Vector3.UP)
	camera.fov = 62
	add_child(camera)
	camera.current = true

	_make_box("Jungle path", Vector3(7.2, 0.25, 90), Vector3(0, -0.2, -34), Color(0.20, 0.31, 0.20))
	for x in [-1.0, 1.0]:
		_make_box("Lane marker", Vector3(0.035, 0.02, 90), Vector3(x, -0.055, -34), Color(0.82, 0.78, 0.47))
	for side in [-1, 1]:
		for i in range(12):
			var z := -float(i) * 7.5
			_make_tree(Vector3(float(side) * (5.0 + float(i % 3) * 0.5), 0, z))

func _make_tree(pos: Vector3) -> void:
	var trunk := _make_cylinder("Tree trunk", 0.28, 3.2, pos + Vector3(0, 1.6, 0), Color(0.28, 0.16, 0.09))
	var crown := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.35
	mesh.height = 2.7
	crown.mesh = mesh
	crown.position = pos + Vector3(0, 3.4, 0)
	crown.scale = Vector3(1.0, 1.15, 0.9)
	crown.material_override = _mat(Color(0.08, 0.34, 0.16), 0.85)
	add_child(crown)

func _build_player() -> void:
	player = Node3D.new()
	player.position = Vector3(0, 0, 1.0)
	add_child(player)
	player_visual = Node3D.new()
	player.add_child(player_visual)

	_make_player_part("Body", CapsuleMesh.new(), Vector3(0, 1.25, 0), Vector3(0.72, 1.0, 0.52), Color(0.10, 0.55, 0.78))
	_make_player_part("Head", SphereMesh.new(), Vector3(0, 2.15, -0.03), Vector3(0.55, 0.58, 0.52), Color(0.72, 0.43, 0.25))
	_make_player_part("Hair", SphereMesh.new(), Vector3(0, 2.42, 0.02), Vector3(0.58, 0.30, 0.55), Color(0.08, 0.045, 0.03))
	left_leg = _make_player_part("Left leg", CapsuleMesh.new(), Vector3(-0.22, 0.48, 0), Vector3(0.24, 0.65, 0.25), Color(0.12, 0.16, 0.24))
	right_leg = _make_player_part("Right leg", CapsuleMesh.new(), Vector3(0.22, 0.48, 0), Vector3(0.24, 0.65, 0.25), Color(0.12, 0.16, 0.24))
	left_arm = _make_player_part("Left arm", CapsuleMesh.new(), Vector3(-0.52, 1.35, 0), Vector3(0.19, 0.65, 0.19), Color(0.72, 0.43, 0.25))
	right_arm = _make_player_part("Right arm", CapsuleMesh.new(), Vector3(0.52, 1.35, 0), Vector3(0.19, 0.65, 0.19), Color(0.72, 0.43, 0.25))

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
	hud.text = "FRUIT RUN 3D   •   FRUITS : 0\nGlisse ton doigt pour changer de voie, sauter ou glisser."
	hud.position = Vector2(22, 22)
	hud.add_theme_font_size_override("font_size", 20)
	hud.add_theme_color_override("font_color", Color.WHITE)
	layer.add_child(hud)

func _process(delta: float) -> void:
	elapsed += delta
	spawn_clock += delta
	player.position.x = move_toward(player.position.x, LANES[lane], delta * 12.0)
	var stride := sin(elapsed * 12.0) * 0.48
	left_leg.rotation.x = stride
	right_leg.rotation.x = -stride
	left_arm.rotation.x = -stride * 0.75
	right_arm.rotation.x = stride * 0.75
	player_visual.position.y = abs(sin(elapsed * 12.0)) * 0.045

	for item in objects.duplicate():
		item.position.z += RUN_SPEED * delta
		if item.position.z > 4.0:
			objects.erase(item)
			item.queue_free()
			continue
		if abs(item.position.z - player.position.z) < 0.85 and abs(item.position.x - player.position.x) < 0.8:
			if item.is_in_group("fruit"):
				score += 1
				hud.text = "FRUIT RUN 3D   •   FRUITS : %d\nGlisse ton doigt pour changer de voie, sauter ou glisser." % score
				objects.erase(item)
				item.queue_free()
			else:
				hud.text = "Obstacle ! Évite-le avec un geste tactile.   •   FRUITS : %d" % score

	if spawn_clock > 1.15:
		spawn_clock = 0.0
		_spawn_pattern()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			touch_origin = event.position
		else:
			_apply_swipe(event.position - touch_origin)
	elif event is InputEventMouseButton and event.pressed:
		touch_origin = event.position
	elif event is InputEventMouseButton and not event.pressed:
		_apply_swipe(event.position - touch_origin)

func _apply_swipe(delta: Vector2) -> void:
	if delta.length() < 35:
		return
	if abs(delta.x) > abs(delta.y):
		lane = clampi(lane + (1 if delta.x > 0 else -1), 0, 2)
	else:
		# Animations de saut/glissade à connecter à la prochaine étape.
		player_visual.position.y = 0.35 if delta.y < 0 else -0.12

func _spawn_pattern() -> void:
	var chosen_lane := randi_range(0, 2)
	if randf() < 0.72:
		_make_fruit(chosen_lane)
	else:
		_make_obstacle(chosen_lane)

func _make_fruit(lane_index: int) -> void:
	var fruit := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.42
	mesh.height = 0.84
	fruit.mesh = mesh
	fruit.position = Vector3(LANES[lane_index], 1.0, SPAWN_Z)
	fruit.material_override = _mat(Color(1.0, 0.18, 0.12), 0.28, 0.1)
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
