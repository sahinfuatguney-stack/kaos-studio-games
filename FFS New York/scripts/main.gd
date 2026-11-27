extends Node3D

const WALK_SPEED := 6.0
const SPRINT_SPEED := 9.5
const GRAVITY := 22.0
const MOUSE_SENSITIVITY := 0.0025

var player: CharacterBody3D
var vehicle: Node3D
var camera_pivot: Node3D
var camera: Camera3D
var hud_label: Label
var mission_label: Label

var camera_yaw := 0.0
var camera_pitch := deg_to_rad(-12.0)
var in_vehicle := false
var vehicle_speed := 0.0
var clue_found := false
var message_time := 0.0
var status_message := "Thomas Light: Hasarlı aracı bul."
var start_player_position := Vector3(0.0, 0.1, 8.0)
var start_vehicle_position := Vector3(0.0, 0.0, -15.0)


func _ready() -> void:
	_setup_input()
	_build_city()
	_build_vehicle()
	_build_player()
	_build_hud()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_yaw -= event.relative.x * MOUSE_SENSITIVITY
		camera_pitch = clampf(
			camera_pitch - event.relative.y * MOUSE_SENSITIVITY,
			deg_to_rad(-55.0),
			deg_to_rad(12.0)
		)
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.keycode == KEY_E:
			_interact()
		elif event.keycode == KEY_R:
			_reset_world()


func _physics_process(delta: float) -> void:
	if in_vehicle:
		_drive_vehicle(delta)
	else:
		_move_player(delta)

	_update_camera(delta)
	_update_hud(delta)


func _setup_input() -> void:
	_bind_key("move_forward", KEY_W)
	_bind_key("move_back", KEY_S)
	_bind_key("move_left", KEY_A)
	_bind_key("move_right", KEY_D)


func _bind_key(action_name: String, keycode: Key) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	var key_event := InputEventKey.new()
	key_event.physical_keycode = keycode
	InputMap.action_add_event(action_name, key_event)


func _build_city() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = ProceduralSkyMaterial.new()
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.38, 0.42, 0.62)
	environment.ambient_light_energy = 0.65
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
	sun.light_color = Color(1.0, 0.72, 0.66)
	sun.light_energy = 0.8
	add_child(sun)

	var ground_body := StaticBody3D.new()
	ground_body.name = "GroundCollision"
	ground_body.position.y = -0.25
	var ground_collision := CollisionShape3D.new()
	var ground_shape := BoxShape3D.new()
	ground_shape.size = Vector3(90, 0.5, 180)
	ground_collision.shape = ground_shape
	ground_body.add_child(ground_collision)
	add_child(ground_body)

	_add_box("Road", Vector3(0, -0.18, 0), Vector3(24, 0.35, 150), Color(0.105, 0.12, 0.16))
	_add_box("Left sidewalk", Vector3(-13.3, -0.05, 0), Vector3(2.8, 0.45, 150), Color(0.32, 0.31, 0.34))
	_add_box("Right sidewalk", Vector3(13.3, -0.05, 0), Vector3(2.8, 0.45, 150), Color(0.32, 0.31, 0.34))
	_add_box("Left city block", Vector3(-31, -0.3, 0), Vector3(30, 0.5, 150), Color(0.13, 0.19, 0.2))
	_add_box("Right city block", Vector3(31, -0.3, 0), Vector3(30, 0.5, 150), Color(0.13, 0.19, 0.2))

	for z in range(-68, 72, 8):
		_add_box("Road marking", Vector3(0, 0.012, float(z)), Vector3(0.18, 0.025, 3.2), Color(0.85, 0.75, 0.53))

	var building_colors: Array[Color] = [
		Color(0.13, 0.19, 0.29),
		Color(0.21, 0.16, 0.27),
		Color(0.12, 0.24, 0.27),
		Color(0.24, 0.22, 0.29)
	]
	for side in [-1.0, 1.0]:
		for index in range(16):
			var height := 8.0 + float((index * 7) % 15)
			var width := 7.0 + float(index % 3) * 1.3
			var z := -62.0 + float(index) * 8.1
			var x := side * (19.0 + float(index % 2) * 2.0)
			var building_position := Vector3(x, height * 0.5, z)
			var building_size := Vector3(width, height, 6.8)
			_add_box(
				"City building %02d" % index,
				building_position,
				building_size,
				building_colors[index % building_colors.size()]
			)
			var building_body := StaticBody3D.new()
			building_body.position = building_position
			var building_collision := CollisionShape3D.new()
			var building_shape := BoxShape3D.new()
			building_shape.size = building_size
			building_collision.shape = building_shape
			building_body.add_child(building_collision)
			add_child(building_body)
			_add_windows(x, height, z, side, index)

		for lamp_index in range(8):
			var lamp_z := -56.0 + float(lamp_index) * 17.0
			var lamp_x := side * 11.7
			_add_box("Street lamp pole", Vector3(lamp_x, 2.2, lamp_z), Vector3(0.13, 4.4, 0.13), Color(0.08, 0.1, 0.14))
			_add_box("Street lamp glow", Vector3(lamp_x, 4.45, lamp_z), Vector3(0.75, 0.16, 0.45), Color(1.0, 0.68, 0.35))

	_add_box("Distant skyline", Vector3(0, 12, -82), Vector3(100, 24, 4), Color(0.08, 0.1, 0.2))


func _add_windows(building_x: float, height: float, building_z: float, side: float, index: int) -> void:
	var facing_x := building_x - side * 3.56
	var rows := int(height / 2.4)
	for row in range(1, rows):
		for col in range(3):
			var window_color := Color(0.3, 0.72, 0.78) if (row + col + index) % 4 != 0 else Color(1.0, 0.68, 0.36)
			_add_box(
				"Window",
				Vector3(facing_x, float(row) * 2.2, building_z - 2.0 + float(col) * 2.0),
				Vector3(0.08, 0.8, 0.85),
				window_color
			)


func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "ThomasLight"
	player.position = start_player_position
	add_child(player)

	var collision := CollisionShape3D.new()
	var capsule_shape := CapsuleShape3D.new()
	capsule_shape.radius = 0.42
	capsule_shape.height = 1.9
	collision.shape = capsule_shape
	collision.position.y = 0.95
	player.add_child(collision)

	var body_mesh := MeshInstance3D.new()
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = 0.4
	capsule_mesh.height = 1.8
	body_mesh.mesh = capsule_mesh
	body_mesh.position.y = 0.95
	body_mesh.material_override = _material(Color(0.08, 0.1, 0.15))
	player.add_child(body_mesh)

	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.25
	head_mesh.height = 0.5
	head.mesh = head_mesh
	head.position = Vector3(0, 1.95, 0)
	head.material_override = _material(Color(0.72, 0.49, 0.36))
	player.add_child(head)

	var jacket := MeshInstance3D.new()
	var jacket_mesh := BoxMesh.new()
	jacket_mesh.size = Vector3(0.84, 0.58, 0.46)
	jacket.mesh = jacket_mesh
	jacket.position = Vector3(0, 1.25, -0.02)
	jacket.material_override = _material(Color(0.035, 0.045, 0.07))
	player.add_child(jacket)


func _build_vehicle() -> void:
	vehicle = Node3D.new()
	vehicle.name = "DamagedCar"
	vehicle.position = start_vehicle_position
	add_child(vehicle)

	_add_vehicle_box("Body", Vector3(0, 0.72, 0), Vector3(2.1, 0.62, 4.0), Color(0.38, 0.12, 0.2))
	_add_vehicle_box("Cabin", Vector3(0, 1.2, -0.2), Vector3(1.55, 0.65, 1.85), Color(0.12, 0.28, 0.34))
	for side in [-1.0, 1.0]:
		for z in [-1.35, 1.35]:
			_add_vehicle_box("Wheel", Vector3(side * 1.06, 0.36, z), Vector3(0.38, 0.68, 0.78), Color(0.025, 0.03, 0.045))
	_add_vehicle_box("Front bumper", Vector3(0, 0.48, -2.05), Vector3(1.8, 0.18, 0.16), Color(0.07, 0.08, 0.1))
	_add_vehicle_box("Rear bumper", Vector3(0, 0.48, 2.05), Vector3(1.8, 0.18, 0.16), Color(0.07, 0.08, 0.1))


func _add_vehicle_box(node_name: String, local_position: Vector3, size: Vector3, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.position = local_position
	mesh_instance.material_override = _material(color)
	vehicle.add_child(mesh_instance)


func _add_box(node_name: String, position: Vector3, size: Vector3, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.position = position
	mesh_instance.material_override = _material(color)
	add_child(mesh_instance)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82
	return material


func _move_player(delta: float) -> void:
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var forward := Vector3(sin(camera_yaw), 0.0, -cos(camera_yaw))
	var right := Vector3(cos(camera_yaw), 0.0, sin(camera_yaw))
	var direction := (right * input_vector.x + forward * -input_vector.y).normalized()
	var speed := SPRINT_SPEED if Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED

	player.velocity.x = direction.x * speed
	player.velocity.z = direction.z * speed
	if not player.is_on_floor():
		player.velocity.y -= GRAVITY * delta
	else:
		player.velocity.y = 0.0
	player.move_and_slide()
	player.rotation.y = camera_yaw


func _drive_vehicle(delta: float) -> void:
	var throttle := Input.get_axis("move_back", "move_forward")
	var steering := Input.get_axis("move_left", "move_right")
	vehicle_speed = move_toward(vehicle_speed, throttle * 22.0, 18.0 * delta)
	if absf(vehicle_speed) > 0.15:
		vehicle.rotation.y -= steering * delta * signf(vehicle_speed) * minf(absf(vehicle_speed) / 7.0, 1.0) * 1.8
	var forward := Vector3(sin(vehicle.rotation.y), 0.0, -cos(vehicle.rotation.y))
	vehicle.position += forward * vehicle_speed * delta
	vehicle.position.x = clampf(vehicle.position.x, -10.0, 10.0)
	vehicle.position.z = clampf(vehicle.position.z, -72.0, 72.0)


func _interact() -> void:
	if in_vehicle:
		in_vehicle = false
		vehicle_speed = 0.0
		player.visible = true
		player.position = vehicle.position + vehicle.global_basis.x * 2.0
		status_message = "Araçtan indin. Sokakları keşfet."
		message_time = 4.0
		return

	var distance_to_car := player.global_position.distance_to(vehicle.global_position)
	if not clue_found and distance_to_car < 4.5:
		clue_found = true
		status_message = "İPUCU: Hasarlı aracın plakasında siyah bir kurt amblemi var."
		message_time = 5.0
		return

	if distance_to_car < 4.5:
		in_vehicle = true
		player.visible = false
		status_message = "Araca bindin. WASD ile sür."
		message_time = 4.0
		return

	status_message = "Hasarlı araca yaklaş ve E tuşuna bas."
	message_time = 3.0


func _update_camera(delta: float) -> void:
	var target_position := vehicle.global_position if in_vehicle else player.global_position
	camera_pivot.global_position = target_position + Vector3(0, 1.45, 0)
	camera_pivot.rotation = Vector3(camera_pitch, camera_yaw, 0)
	var desired_position := camera_pivot.global_position + camera_pivot.global_basis * Vector3(0, 0, 6.5 if not in_vehicle else 9.0)
	camera.global_position = camera.global_position.lerp(desired_position, minf(delta * 8.0, 1.0))
	camera.look_at(target_position + Vector3(0, 1.0, 0), Vector3.UP)


func _build_hud() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	add_child(camera_pivot)

	camera = Camera3D.new()
	camera.name = "ThirdPersonCamera"
	camera.current = true
	camera.fov = 72.0
	add_child(camera)

	var canvas := CanvasLayer.new()
	add_child(canvas)

	var panel := PanelContainer.new()
	panel.position = Vector2(18, 18)
	panel.custom_minimum_size = Vector2(360, 112)
	canvas.add_child(panel)

	var labels := VBoxContainer.new()
	panel.add_child(labels)

	var title := Label.new()
	title.text = "FFS NEW YORK"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.35, 0.93, 0.88))
	labels.add_child(title)

	mission_label = Label.new()
	mission_label.text = "GÖREV 01 · KAYIP PLAKA"
	mission_label.add_theme_font_size_override("font_size", 15)
	labels.add_child(mission_label)

	hud_label = Label.new()
	hud_label.text = "Thomas Light | WASD: hareket | E: etkileşim"
	hud_label.add_theme_font_size_override("font_size", 13)
	labels.add_child(hud_label)

	var hint := Label.new()
	hint.text = "Fare: kamera · Shift: koş · Esc: fareyi bırak · R: sıfırla"
	hint.position = Vector2(18, 142)
	hint.add_theme_color_override("font_color", Color(0.86, 0.88, 0.95))
	canvas.add_child(hint)


func _update_hud(delta: float) -> void:
	if message_time > 0.0:
		message_time -= delta
	elif not in_vehicle:
		status_message = "Hasarlı araca yaklaş ve E tuşuna bas."
	else:
		status_message = "WASD ile sür · E ile araçtan in."
	hud_label.text = status_message
	if clue_found:
		mission_label.text = "GÖREV 01 · İPUCU BULUNDU"


func _reset_world() -> void:
	in_vehicle = false
	vehicle_speed = 0.0
	vehicle.position = start_vehicle_position
	vehicle.rotation = Vector3.ZERO
	player.position = start_player_position
	player.velocity = Vector3.ZERO
	player.visible = true
	status_message = "Başa döndün. Hasarlı aracı bul."
	message_time = 4.0
