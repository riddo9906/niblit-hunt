extends SceneTree

func _init() -> void:
	for p in ["res://assets/characters/hunter.glb", "res://assets/characters/brambletusk.glb"]:
		print("=== ", p)
		var res = load(p)
		if res == null:
			print("FAILED LOAD")
			continue
		var inst = res.instantiate()
		root.add_child(inst)
		# wait one frame
		await process_frame
		_dump(inst, "")
		inst.queue_free()
	quit()

func _dump(n: Node, indent: String) -> void:
	if n is Node3D:
		var aabb := _aabb(n)
		print(indent, n.get_class(), " ", n.name, " pos=", n.position, " rot=", n.rotation_degrees, " scale=", n.scale, " aabb=", aabb)
	else:
		print(indent, n.get_class(), " ", n.name)
	for c in n.get_children():
		_dump(c, indent + "  ")

func _aabb(n: Node) -> AABB:
	if n is MeshInstance3D and n.mesh != null:
		return n.get_aabb()
	var r := AABB()
	var first := true
	for c in n.get_children():
		var ca := _aabb(c)
		if first:
			r = ca
			first = false
		else:
			r = r.merge(ca)
	if first:
		return AABB()
	return r