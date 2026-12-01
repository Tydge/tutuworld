extends RefCounted
## Disposes of a live world between frames while the travel UI stays responsive.
static func dispose(origin: Node, leaving_map: bool, report := Callable()) -> void:
	var tree := origin.get_tree()
	var session: Node = origin.session
	# Exit normally so world and network callbacks finish while all their nodes
	# still exist. Free the detached hierarchy a few milliseconds at a time.
	# Detached nodes live across several frames. Autoload signals must stop
	# targeting their HUD and actors before any children are deleted.
	for entry in session.get_signal_list():
		for connection in session.get_signal_connection_list(entry.name):
			var callback:Callable=connection.callable
			var target:=callback.get_object() as Node
			if is_instance_valid(target) and (target==origin or origin.is_ancestor_of(target)):
				session.disconnect(entry.name,callback)
	var total_nodes:=tree.get_node_count()
	var pending:Array[Node]=[]
	if leaving_map:
		# A city has thousands of active meshes. Disconnect small branches over
		# several frames before exiting the map root. Keep the nodes alive until
		# all exit callbacks have run, including the map's own cleanup.
		var branches:Array[Node]=[]
		branches.append_array(origin.npcs)
		branches.append_array(origin.scenery.get_children())
		var next_frame:=Time.get_ticks_usec()+5000
		var removed:=0
		for branch:Node in branches:
			var parent:=branch.get_parent()
			if parent!=null and branch.is_inside_tree():
				parent.remove_child(branch)
				pending.append(branch)
			removed+=1
			if Time.get_ticks_usec()>=next_frame:
				if report.is_valid():report.call(.31*removed/branches.size())
				await tree.process_frame
				next_frame=Time.get_ticks_usec()+5000
	tree.current_scene=null
	tree.root.remove_child(origin)
	var departing_count:=maxi(1,total_nodes-tree.get_node_count())
	var cleared:=0
	pending.append(origin)
	var deadline:=Time.get_ticks_usec()+8000
	while not pending.is_empty():
		var node:Node=pending.back()
		# Mesh outlines and collision shapes have short, passive subtrees.
		# Let the engine dispose of these together instead of walking every leaf.
		if node.get_child_count()>0 and not (node is MeshInstance3D or node is CollisionObject3D and not node.get_script()):
			pending.append(node.get_child(-1))
		else:
			pending.pop_back()
			cleared+=1+node.get_child_count()
			node.free()
		if Time.get_ticks_usec()>=deadline:
			if report.is_valid():report.call(.31+.69*minf(1.,float(cleared)/departing_count))
			await tree.process_frame
			deadline=Time.get_ticks_usec()+8000
