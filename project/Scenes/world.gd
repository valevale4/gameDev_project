extends Node3D

const WORLD_WIDTH = 80
const WORLD_DEPTH = 80
const WORLD_HEIGHT = 200
const GROUND_HEIGHT = 50
const DIRT_HEIGHT = 2

const TREE_PER_BLOCKS = 150
const TREE_MIN_HEIGHT = 4
const TREE_MAX_HEIGHT = 6
const TREE_COUNT = int(WORLD_WIDTH * WORLD_DEPTH / TREE_PER_BLOCKS)

const TUNNEL_COUNT = 2
const TUNNEL_RADIUS = 3
const TUNNEL_SEGMENT_LENGTH = 20	# wie viele Blöcke pro Richtung
const TUNNEL_DIRECTION_CHANGES = 5	# wie oft die Richtung neu wählen
const TUNNEL_BRANCH_CHANCE = 0.01	# % per every one of TUNNEL_SEGMENT_LENGTH

var vox = []
var world_data = {}
var occupied_positions = {}
var multi_meshes = {}

var block_rules = {
	"coal": {
		"chance": 0.01,
		"min_y": 1,
		"max_y": 100
	},
	"iron": {
		"chance": 0.005,
		"min_y": 1,
		"max_y": 80
	},
	"diamond": {
		"chance": 0.001,
		"min_y": 1,
		"max_y": 10
	},
	"emerald": {
		"chance": 0.001,
		"min_y": 1,
		"max_y": 60
	},
	"redstone": {
		"chance": 0.005,
		"min_y": 1,
		"max_y": 60
	}
}

func _ready():
	print("Generating world...")
	
	setup_multimesh_for_block("stone", "res://textures/stone_group.png")
	setup_multimesh_for_block("dirt", "res://textures/dirt_group.png")
	setup_multimesh_for_block("grass", "res://textures/grass_block_group.png")
	setup_multimesh_for_block("coal", "res://textures/coal_ore_group.png")
	setup_multimesh_for_block("diamond", "res://textures/diamond_ore_group.png")
	setup_multimesh_for_block("emerald", "res://textures/emerald_ore_group.png")
	setup_multimesh_for_block("leaves", "res://textures/oak_leaves_group.png")
	setup_multimesh_for_block("iron", "res://textures/iron_ore_group.png")
	setup_multimesh_for_block("log", "res://textures/oak_log_group.png")
	setup_multimesh_for_block("redstone", "res://textures/redstone_ore_group.png")
	
	#Array mit allen Blöcken
	init_voxel_array()
	generate_voxel_world()
	generate_tunnels()
	place_trees(TREE_COUNT)
	#Array Blöcke plazieren
	build_world_multimesh()
	
	spawn_player()

func init_voxel_array():
	vox.resize(WORLD_WIDTH)
	for x in range(WORLD_WIDTH):
		vox[x] = []
		for y in range(WORLD_HEIGHT):
			vox[x].append([])
			for z in range(WORLD_DEPTH):
				vox[x][y].append("air")

func setup_multimesh_for_block(name: String, texture_path: String):
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()

	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = WORLD_HEIGHT*WORLD_DEPTH*WORLD_WIDTH
	mm.mesh = create_block_mesh(texture_path)

	mmi.multimesh = mm
	add_child(mmi)

	multi_meshes[name] = {
		"mmi": mmi,
		"mm": mm,
		"count": 0
	}

func generate_tunnels():
	var starts = []
	for i in range(TUNNEL_COUNT):
		var sx = randi() % WORLD_WIDTH
		var sz = randi() % WORLD_DEPTH
		var sy = get_ground_height(sx, sz)
		starts.append(Vector3(sx, sy, sz))
	for s in starts:
		carve_tunnel(s, TUNNEL_DIRECTION_CHANGES)

func carve_tunnel(start_pos: Vector3, remaining_segments: int):
	_carve_recursive(start_pos, remaining_segments)

func _carve_recursive(pos: Vector3, remaining_segments: int):
	if remaining_segments <= 0:
		return
	# Neue zufällige Richtung erzeugen, nie hoch
	var dir = Vector3(
		randf_range(-1, 1),
		randf_range(-1, -0.1),	# nur leicht nach unten
		randf_range(-1, 1)
	).normalized()
	# Segment bauen
	for i in range(TUNNEL_SEGMENT_LENGTH):
		# Bewegung
		pos += dir
		var x = int(pos.x)
		var y = int(pos.y)
		var z = int(pos.z)
		# Bounds check
		if x < 3 or x >= WORLD_WIDTH - 3: continue
		if z < 3 or z >= WORLD_DEPTH - 3: continue
		if y < 5 or y >= GROUND_HEIGHT - 2: continue
		# Tunnelradius freiräumen
		for dx in range(-TUNNEL_RADIUS, TUNNEL_RADIUS + 1):
			for dy in range(-TUNNEL_RADIUS, TUNNEL_RADIUS + 1):
				for dz in range(-TUNNEL_RADIUS, TUNNEL_RADIUS + 1):
					if Vector3(dx, dy, dz).length() <= TUNNEL_RADIUS:
						var nx = x + dx
						var ny = y + dy
						var nz = z + dz
						if nx >= 0 and nx < WORLD_WIDTH \
						and ny >= 0 and ny < WORLD_HEIGHT \
						and nz >= 0 and nz < WORLD_DEPTH:
							vox[nx][ny][nz] = "air"
		# Verzweigung checken
		if randf() < TUNNEL_BRANCH_CHANCE:
			# neue Neben-Tunnel starten
			_carve_recursive(Vector3(x, y, z), remaining_segments - 1)
	# nach diesem Segment neue Richtung beginnen
	_carve_recursive(pos, remaining_segments - 1)

func create_block_mesh(texture_path: String) -> Mesh:
	var mesh := BoxMesh.new()

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(texture_path)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST  # Pixel-Look
	mat.metallic = 0.0
	mat.roughness = 1.0

	mesh.material = mat
	return mesh

func generate_voxel_world():
	randomize()
	# Height noice for hills
	var height_noise := FastNoiseLite.new()
	height_noise.seed = randi()
	height_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	height_noise.frequency = 0.01
	for x in range(WORLD_WIDTH):
		for z in range(WORLD_DEPTH):
			# height map
			var n = height_noise.get_noise_2d(x, z)
			var height = int(remap(n, -1, 1, GROUND_HEIGHT - 10, GROUND_HEIGHT + 10))
			height = clamp(height, 3, GROUND_HEIGHT + 10)
			for y in range(height):
				if y <= 4:
					vox[x][y][z] = "stone"
					continue
				# BLOCK FILLING
				if y < height - DIRT_HEIGHT - 1:
					var ore = get_random_ore(y)
					if ore != "":
						spawn_ore_vein(ore, Vector3(x, y, z))
					else:
						vox[x][y][z] = "stone"
				elif y < height - 1:
					vox[x][y][z] = "dirt"
				else:
					vox[x][y][z] = "grass"

func build_world_multimesh():
	for x in range(WORLD_WIDTH):
		for y in range(WORLD_HEIGHT):
			for z in range(WORLD_DEPTH):
				var block = vox[x][y][z]
				if block != "air":
					spawn_block(block, Vector3(x, y, z))

func get_random_ore(y: int) -> String:
	for ore_type in block_rules.keys():
		var rule = block_rules[ore_type]

		# Y-Level prüfen
		if y < rule["min_y"] or y > rule["max_y"]:
			continue

		# Chance würfeln
		if randf() < rule["chance"]:
			return ore_type

	return ""  # kein Ore

func spawn_ore_vein(block_type: String, origin: Vector3):
	var vein_size = randi_range(4, 8)
	vox[origin.x][origin.y][origin.z] = block_type
	
	for i in range(vein_size):
		var offset = Vector3(
			randi_range(-1, 1),
			randi_range(-1, 1),
			randi_range(-1, 1)
		)
		var pos = origin + offset
		if is_valid_position(pos):
			vox[pos.x][pos.y][pos.z] = block_type

func spawn_block(block_type: String, pos: Vector3):
	var data = multi_meshes[block_type]
	var mm: MultiMesh = data["mm"]
	var i = data["count"]
	
	var transform := Transform3D()
	transform.origin = pos
	
	mm.set_instance_transform(i, transform)
	data["count"] += 1

func is_valid_position(pos: Vector3) -> bool:
	return pos.x >= 0 and pos.x < WORLD_WIDTH and \
		   pos.y >= 0 and pos.y < GROUND_HEIGHT and \
		   pos.z >= 0 and pos.z < WORLD_DEPTH

func spawn_player():
	var player_scene = preload("res://Scenes/Player.tscn")
	var player = player_scene.instantiate()
	player.position = Vector3(WORLD_WIDTH / 2, GROUND_HEIGHT+4, WORLD_DEPTH / 2)
	add_child(player)

func place_trees(tree_count):
	print("now the trees get placed")
	for i in tree_count:
		var pos = get_tree_position()
		print(pos)
		if pos != null:
			build_tree(pos)

func get_ground_height(x, z):
	# walk down from top
	for y in range(GROUND_HEIGHT, -1, -1):
		if vox[x][y][z] == "grass":
			return y
	return -1

func get_tree_position():
	for attempt in range(30):
		var x = randi() % WORLD_WIDTH
		var z = randi() % WORLD_DEPTH
		var y = get_ground_height(x, z)
		if y != -1 and not occupied_positions.has(Vector3(x, y, z)):
			occupied_positions[Vector3(x, y, z)] = true
			return Vector3(x, y + 1, z)
	return null

func build_tree(start_pos: Vector3):
	var trunk_height = TREE_MIN_HEIGHT + randi() % (TREE_MAX_HEIGHT - TREE_MIN_HEIGHT + 1)
	var sy = int(start_pos.y)
	var sx = int(start_pos.x)
	var sz = int(start_pos.z)
	# Stamm
	for y in range(trunk_height):
		vox[start_pos.x][start_pos.y+y][start_pos.z] = "log"
	# Blätter (um die obersten 2)
	for y in range(trunk_height - 2, trunk_height + 1):
		for dx in [-2, -1, 0, 1, 2]:
			for dz in [-2, -1, 0, 1, 2]:
				if dx == 0 and dz == 0:
					continue  # Skip the center
				var nx = sx + dx
				var ny = sy + y
				var nz = sz + dz
				if nx >= 0 and nx < WORLD_WIDTH \
				and ny >= 0 and ny < WORLD_HEIGHT \
				and nz >= 0 and nz < WORLD_DEPTH:
					vox[nx][ny][nz] = "leaves"
	# Add the top leaf at the very top
	vox[start_pos.x][start_pos.y+trunk_height][start_pos.z] = "leaves"
