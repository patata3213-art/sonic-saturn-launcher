extends SubViewportContainer

const STAGE:=preload("res://radiant/stage.tscn")
var cam:=Camera3D.new()
var portrait:=TextureRect.new()
var drift:=Vector2.ZERO

func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	stretch=true
	stretch_shrink=2
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	var view:=SubViewport.new()
	view.own_world_3d=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(view)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#171533")
	cam.environment=env
	cam.fov=57
	view.add_child(cam)
	var stage=STAGE.instantiate()
	stage.solid=false
	view.add_child(stage)
	position_camera()
	portrait.texture=preload("res://radiant/sonic.webp")
	portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(portrait)

func position_camera():
	cam.position=Vector3(6.3+drift.x*.85,4.7-drift.y*.42,6.8)
	cam.look_at(Vector3(.5,2,-11))

func _process(delta:float):
	var target:Vector2=(get_local_mouse_position()/size.max(Vector2.ONE)*2-Vector2.ONE).clamp(-Vector2.ONE,Vector2.ONE)
	if not get_window().has_focus():target=Vector2.ZERO
	drift=drift.lerp(target,1-exp(-4*delta))
	position_camera()
	frame_portrait(portrait)

func frame_portrait(sprite:TextureRect):
	var area:=size
	var width:=minf(area.x*.36,area.y*.46)
	sprite.size=Vector2(width,width)
	sprite.position=Vector2(area.x-width-24,24)+drift*9
