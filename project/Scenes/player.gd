extends CharacterBody3D

# Bewegung
@export var speed := 15.0
@export var sprint_multiplier := 3.0
@export var jump_speed := speed

# Kamera
@onready var cam := $Camera3D
@onready var mining_ray = $Camera3D/MiningRay
var yaw := 0.0
var pitch := 0.0
const MINE_DISTANCE = 5.0

func _ready():
	print("Camera:", cam)
	print("Ray:", mining_ray)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _unhandled_input(event):
	if event is InputEventMouseMotion:
		yaw -= event.relative.x * 0.1
		pitch -= event.relative.y * 0.1
		pitch = clamp(pitch, -89, 89)
		rotation_degrees.y = yaw
		cam.rotation_degrees.x = pitch

func _physics_process(delta):
	# Basisbewegung
	var input_dir = Vector3.ZERO
	if Input.is_action_pressed("move_forward"):
		input_dir -= transform.basis.z
	if Input.is_action_pressed("move_back"):
		input_dir += transform.basis.z
	if Input.is_action_pressed("move_left"):
		input_dir -= transform.basis.x
	if Input.is_action_pressed("move_right"):
		input_dir += transform.basis.x
	input_dir.y = 0
	input_dir = input_dir.normalized()
	
	# Sprint
	var current_speed = speed 
	if Input.is_action_pressed("fly_down"):
		input_dir -= transform.basis.y # fly down for now maybe sprint later
	if Input.is_action_pressed("jump"):
		input_dir += transform.basis.y
	if Input.is_action_pressed("sprint"):
		current_speed = speed * sprint_multiplier

	# Bewegung + Gravity
	velocity.x = input_dir.x * current_speed
	velocity.z = input_dir.z * current_speed
	velocity.y = input_dir.y * current_speed
	
	move_and_slide()
	#Block abbauen
	if Input.is_action_just_pressed("break"):
		mine_block()


func mine_block():
	print("mining a block")

	if mining_ray.is_colliding():
		var obj = mining_ray.get_collider()
		if obj and obj.is_in_group("block"):
			obj.queue_free()
			print("Mined block at ", obj.position)
		else:
			print("not in Group block")
	else :
		print("not colliding")
