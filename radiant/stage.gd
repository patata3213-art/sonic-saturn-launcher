extends Node3D

# Original platforming study. Forward is -Z and each road section is in metres.
@export var solid := true
const WIDTH := 7.0
const COLORS := ["7941a2","7550bf","3655b1","2487bb","2ca7ac","79b173","d7aa54","c97575"]
var rng := RandomNumberGenerator.new()

func unlit(color:Color)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color=color
	return m

func center(t:float)->Vector3:
	return Vector3(4.2*sin(t*.075),.9*sin(t*.11)+t*.022,-t)

func road_point(t:float, lane:float)->Vector3:
	var tangent:Vector3=(center(t+.01)-center(t)).normalized()
	return center(t)+Vector3(-tangent.z,0,tangent.x).normalized()*lane

func quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,color:Color):
	for p in [a,b,c,a,c,d]:
		st.set_color(color)
		st.add_vertex(p)

func road(start:float,end:float):
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var surface:=unlit(Color.WHITE)
	surface.vertex_color_use_as_albedo=true
	surface.cull_mode=BaseMaterial3D.CULL_DISABLED
	st.set_material(surface)
	var t:=start
	while t<end:
		var next:=minf(t+1.4,end)
		for lane in COLORS.size():
			var left:float=WIDTH*(float(lane)/COLORS.size()-.5)
			var right:=left+WIDTH/COLORS.size()
			var color:=Color(COLORS[lane])
			if posmod(floori((t-start)/1.4),4)==0:color=color.lightened(.10)
			quad(st,road_point(t,left),road_point(t,right),road_point(next,right),road_point(next,left),color)
		for side in [-1,1]:
			var edge:float=side*WIDTH*.5
			quad(st,road_point(t,edge),road_point(t,edge+side*.13),road_point(next,edge+side*.13),road_point(next,edge),Color("#c8faff"))
			quad(st,road_point(t,edge),road_point(next,edge),road_point(next,edge)-Vector3.UP*.45,road_point(t,edge)-Vector3.UP*.45,Color("#39418d"))
		t=next
	var deck:=MeshInstance3D.new()
	deck.mesh=st.commit()
	add_child(deck)
	if solid:
		deck.create_trimesh_collision()
		var shape:ConcavePolygonShape3D=deck.get_child(0).get_child(0).shape
		shape.backface_collision=true

func place(mesh:Mesh,at:Vector3,paint:Material)->MeshInstance3D:
	var obj:=MeshInstance3D.new()
	obj.mesh=mesh
	obj.position=at
	obj.material_override=paint
	add_child(obj)
	return obj

func crystal_mesh()->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 6:
		var a:=Vector3(cos(side*TAU/6)*.72,0,sin(side*TAU/6)*.72)
		var b:=a.rotated(Vector3.UP,-TAU/6)
		for p in [a,b,Vector3.UP*1.35,b,a,Vector3.DOWN*1.8]:
			st.set_color(Color.WHITE.darkened(.09*(side%4)+(.22 if p.y<0 else 0.0)))
			st.add_vertex(p)
	return st.commit()

func _ready():
	rng.seed=170717
	road(-20,13)
	road(15.4,35)
	road(37.5,90)
	var ring:=TorusMesh.new()
	ring.inner_radius=.32
	ring.outer_radius=.48
	ring.rings=16
	ring.ring_segments=6
	var gold:=unlit(Color("#ffd75b"))
	for t in [1,4,7,10,12,13,14,15,16,18,21,24,27,30,33,35,36,37,38,41,44,47]:
		var lift:=1.05+maxf(0,1.8-absf(t-14.2))*.68+maxf(0,1.8-absf(t-36.2))*.68
		place(ring,center(t)+Vector3.UP*lift,gold).rotation.x=PI*.5
	var sky:=SphereMesh.new()
	sky.radial_segments=36
	sky.rings=16
	var planet:=place(sky,Vector3(-20,14,-65),unlit(Color("#6556aa")))
	planet.scale=Vector3.ONE*10
	var orbit:=TorusMesh.new()
	orbit.inner_radius=6.3
	orbit.outer_radius=7.1
	orbit.rings=64
	var halo:=place(orbit,planet.position,unlit(Color("#daaddf")))
	halo.rotation=Vector3(.23,0,-.29)
	var crystal:=crystal_mesh()
	var gem_colors:=[unlit(Color("#74dbd8")),unlit(Color("#787edc")),unlit(Color("#bd83cc"))]
	for paint in gem_colors:
		paint.vertex_color_use_as_albedo=true
		paint.cull_mode=BaseMaterial3D.CULL_DISABLED
	for i in 42:
		var t:=rng.randf_range(2,78)
		var at:=road_point(t,rng.randf_range(6.5,19)*(1 if i%2 else -1))
		at.y-=rng.randf_range(1.5,5)
		var jewel:=place(crystal,at,gem_colors[i%3])
		jewel.rotation=Vector3(.15,i*.83,.28)
		jewel.scale=Vector3.ONE*rng.randf_range(.45,1.6)
	# One mesh for the distant stars. Deterministic positions prevent twinkling on resize.
	var stars:=SurfaceTool.new()
	stars.begin(Mesh.PRIMITIVE_TRIANGLES)
	var light:=unlit(Color.WHITE)
	light.vertex_color_use_as_albedo=true
	light.cull_mode=BaseMaterial3D.CULL_DISABLED
	stars.set_material(light)
	for i in 580:
		var p:=Vector3(rng.randf_range(-125,125),rng.randf_range(-40,82),rng.randf_range(-145,-80))
		var r:=rng.randf_range(.06,.24)
		var ink:=Color("#cfe6ff").darkened(rng.randf_range(0,.55))
		quad(stars,p-Vector3.RIGHT*r,p+Vector3.UP*r,p+Vector3.RIGHT*r,p-Vector3.UP*r,ink)
		if i%17==0:quad(stars,p-Vector3.RIGHT*r*.4,p+Vector3.UP*r*3,p+Vector3.RIGHT*r*.4,p-Vector3.UP*r*3,ink)
	var field:=MeshInstance3D.new()
	field.mesh=stars.commit()
	add_child(field)
