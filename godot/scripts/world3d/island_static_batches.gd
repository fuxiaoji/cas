extends RefCounted
## Combine purely decorative, opaque meshes. Facilities with live damage states,
## movable models, lights and shadow-only nodes keep their original instances.
static func gather(parent:Node3D,node:Node,groups:Dictionary)->void:
	if node.has_meta("native_id") or node is MultiMeshInstance3D:return
	if node is Node3D and not node.visible:return
	if node is MeshInstance3D:
		var item:=node as MeshInstance3D
		if item.mesh==null or item.mesh.get_surface_count()!=1 or item.skeleton!=NodePath("") and item.get_node_or_null(item.skeleton) is Skeleton3D:return
		var mat:=item.get_active_material(0) as BaseMaterial3D
		if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.next_pass!=null:return
		var tx:=parent.global_transform.affine_inverse()*item.global_transform
		if tx.basis.determinant()<=0:return
		if item.mesh is ArrayMesh and item.mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:return
		if not (item.mesh is ArrayMesh or item.mesh is PrimitiveMesh):return
		var key:="%d/%d/%d/%d/%d"%[mat.get_instance_id(),item.cast_shadow,floori(tx.origin.x/120.),floori(tx.origin.z/120.),item.layers]
		var group:Dictionary=groups.get_or_add(key,{"items":[],"transforms":[],"material":mat})
		group.items.append(item);group.transforms.append(tx)
		return
	for child in node.get_children():gather(parent,child,groups)

static func bake(parent:Node3D)->void:
	var groups:Dictionary={}
	for child in parent.get_children():gather(parent,child,groups)
	for group:Dictionary in groups.values():
		if group.items.size()<3:continue
		var builder:=SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in group.items.size():
			builder.append_from(group.items[i].mesh,0,group.transforms[i])
		var mesh:=builder.commit()
		if mesh==null:continue
		var batch:=MeshInstance3D.new()
		batch.mesh=mesh;batch.material_override=group.material
		batch.cast_shadow=group.items[0].cast_shadow
		batch.layers=group.items[0].layers
		parent.add_child(batch)
		for item:MeshInstance3D in group.items:item.hide()

