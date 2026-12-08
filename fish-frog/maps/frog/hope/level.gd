extends Node3D
signal activated
signal deactivated
signal completed
const ORIGIN = Vector3(-23.5,0,6.5)
const POND = [Vector2(0,.8),Vector2(1,0),Vector2(3.5,.15),Vector2(5.8,0),Vector2(8.5,.65),Vector2(9,2.2),Vector2(8.8,5),Vector2(8.4,7.4),Vector2(7.2,8.1),Vector2(4.7,8.1),Vector2(2,8.3),Vector2(.3,7.3),Vector2(-.2,4.5)]
var active=false
var unlocked=false
var bark_collected=false
var bark_placed=false
var cap_collected=false
var tape_collected=false
var cap_installed=false
var tape_installed=false
var inspected=false
var finished=false
var clock=0.0
var cap_clock=0.0
var sinking={"P2":-1.0,"P3":-1.0,"P9":-1.0}
var checkpoint="Spawn"
var cooldown=0.0
var hint_time=0.0
var last_hint=""
var intro_shown=false
var controls:Label
var previous_player:Node
var previous_control:Node
var previous_mouse:int
@onready var frog=$Frog
@onready var prompt=$HUD/Prompt
@onready var task=$HUD/Task
@onready var story=$HUD/Story
func _ready():
 process_physics_priority=2
 controls=Label.new()
 controls.name="Controls"
 controls.text="WASD hop   Space jump   E interact\nEsc cursor   Click look"
 controls.add_theme_font_size_override("font_size",17)
 controls.add_theme_constant_override("outline_size",4)
 controls.add_theme_color_override("font_outline_color",Color("1e2b20"))
 $HUD.add_child(controls)
 story.text=""
 get_viewport().size_changed.connect(layout_hud)
 layout_hud()
 frog.restore($Spawn.global_position)
 $HUD.hide()
 $BarkSocket/CollisionShape3D.disabled=true
 $BarkSocket/Art.hide()
 $Tank/InstalledCap.hide()
 $Tank/Patch.hide()
 if "--frog" in OS.get_cmdline_user_args():activate()
# Handle mouse ownership even while the ending temporarily disables movement.
func _input(event):
 if not active:return
 if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
  Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
  frog.orbiting=false
  get_viewport().set_input_as_handled()
 elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
  Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
  get_viewport().set_input_as_handled()
func _notification(what):
 if what==NOTIFICATION_APPLICATION_FOCUS_OUT and active:
  Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
  frog.orbiting=false
func activate()->bool:
 if active:return true
 previous_player=get_parent().get_node_or_null("Player")
 if previous_player:
  if not previous_player.active or not previous_player.get("_rally_queue").is_empty():return false
  previous_control=previous_player.controlled
  if is_instance_valid(previous_control) and previous_control.has_method("set_controlled"):previous_control.set_controlled(false)
  previous_player.active=false
  previous_player.get_node("CameraRig").set_process_unhandled_input(false)
  previous_player.get_node("ControlsHud").hide()
 previous_mouse=Input.mouse_mode
 Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
 active=true
 frog.enabled=true
 frog.camera.make_current()
 $HUD.show()
 if not intro_shown:
  intro_shown=true
  story.text=""
  last_hint=story.text
  hint_time=5.0
  story.show()
 activated.emit()
 return true
func deactivate():
 if not active:return
 active=false
 frog.enabled=false
 frog.velocity=Vector3.ZERO
 $HUD.hide()
 if is_instance_valid(previous_player):
  if is_instance_valid(previous_control) and previous_control.has_method("set_controlled"):previous_control.set_controlled(true)
  previous_player.get_node("CameraRig").set_process_unhandled_input(true)
  previous_player.get_node("ControlsHud").show()
  previous_player.active=true
 Input.mouse_mode=previous_mouse
 deactivated.emit()
# Reach is measured from the frog's chest to the actual visible surface, not the
# object's pivot or its solid collider. The frog body is 0.32 m wide: 0.45 m is ~1.4 lengths.
const INTERACTION_REACH=0.45
const INTERACTION_LABELS={"tank":"Inspect / repair the container","branch":"Lift the jammed branch","bark":"Collect the bark","socket":"Place bark between the stones","cap":"Collect the drifting cap","tape":"Collect the repair tape"}
var interaction_faces={}
func _standing_on(node:Node)->bool:
 return is_instance_valid(frog.last_surface) and (frog.last_surface==node or node.is_ancestor_of(frog.last_surface))
func _triangle_point(p:Vector3,a:Vector3,b:Vector3,c:Vector3)->Vector3:
 var ab=b-a;var ac=c-a;var ap=p-a
 var d1=ab.dot(ap);var d2=ac.dot(ap)
 if d1<=0 and d2<=0:return a
 var bp=p-b;var d3=ab.dot(bp);var d4=ac.dot(bp)
 if d3>=0 and d4<=d3:return b
 var vc=d1*d4-d3*d2
 if vc<=0 and d1>=0 and d3<=0:return a+ab*(d1/(d1-d3))
 var cp=p-c;var d5=ab.dot(cp);var d6=ac.dot(cp)
 if d6>=0 and d5<=d6:return c
 var vb=d5*d2-d1*d6
 if vb<=0 and d2>=0 and d6<=0:return a+ac*(d2/(d2-d6))
 var va=d3*d6-d5*d4
 if va<=0 and d4-d3>=0 and d5-d6>=0:return b+(c-b)*((d4-d3)/((d4-d3)+(d5-d6)))
 var denominator=va+vb+vc
 if absf(denominator)<0.000000001:
  var nearest=a
  for point in [Geometry3D.get_closest_point_to_segment(p,a,b),Geometry3D.get_closest_point_to_segment(p,b,c),Geometry3D.get_closest_point_to_segment(p,c,a)]:
   if p.distance_squared_to(point)<p.distance_squared_to(nearest):nearest=point
  return nearest
 return a+ab*(vb/denominator)+ac*(vc/denominator)
func _surface_point(mesh:MeshInstance3D,origin:Vector3)->Vector3:
 var box: AABB=mesh.global_transform*mesh.get_aabb()
 var box_point=origin.clamp(box.position,box.end)
 if origin.distance_to(box_point)>INTERACTION_REACH:return Vector3.INF
 if not interaction_faces.has(mesh):interaction_faces[mesh]=mesh.mesh.get_faces()
 var faces:PackedVector3Array=interaction_faces[mesh]
 var closest=Vector3.INF;var best=INTERACTION_REACH*INTERACTION_REACH
 for i in range(0,faces.size(),3):
  var point=_triangle_point(origin,mesh.to_global(faces[i]),mesh.to_global(faces[i+1]),mesh.to_global(faces[i+2]))
  var distance=origin.distance_squared_to(point)
  if distance<=best:closest=point;best=distance
 return closest
func _can_reach(mesh:MeshInstance3D,object:Node3D)->bool:
 var origin=frog.global_position+Vector3.UP*.16
 var point=_surface_point(mesh,origin)
 if point==Vector3.INF:return false
 var query=PhysicsRayQueryParameters3D.create(origin,point,1,[frog.get_rid()])
 var hit=get_world_3d().direct_space_state.intersect_ray(query)
 if hit.is_empty():return true
 # A solid target may be hit before its visible surface; unrelated props block reach.
 return hit.collider==object or object.is_ancestor_of(hit.collider)
func target()->String:
 if not active or finished or not frog.enabled or frog.waiting_for_release or not frog.is_on_floor():return ""
 if _can_reach($Tank/Barrel/Shell,$Tank):return "tank"
 # Preserve the puzzle's approach platforms; reach never substitutes for traversal.
 if not unlocked and _standing_on($ReleaseRock) and _can_reach($Branch/OriginalForkedBranch,$Branch):return "branch"
 if not bark_collected and (_standing_on($Hub) or _standing_on($BarkPickup)) and _can_reach($BarkPickup/Art,$BarkPickup):return "bark"
 if bark_collected and not bark_placed and _standing_on($P8) and _can_reach($BarkSocket/Art,$BarkSocket):return "socket"
 if not cap_collected and (_standing_on($P11) or _standing_on($P12) or _standing_on($CapRock) or _standing_on($CapCarrier/Cap)) and _can_reach($CapCarrier/Cap/Art,$CapCarrier/Cap):return "cap"
 if not tape_collected and (_standing_on($TapeIsland) or _standing_on($Tape)) and _can_reach($Tape/Art,$Tape):return "tape"
 return ""
func _hide_collectible(node:Node3D):
 node.hide()
 for shape in node.find_children("*","CollisionShape3D",true,false):shape.set_deferred("disabled",true)
func _refresh_interaction_prompt():
 var t=target()
 prompt.text="E  "+INTERACTION_LABELS[t] if t!="" else ""
 if frog.waiting_for_release:prompt.text="Release movement keys to settle."
func _unhandled_key_input(event):
 if active and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_E:
  interact()
  get_viewport().set_input_as_handled()
func interact():
 match target():
  "tank":
   if not inspected:
    inspected=true
    story.text="The container is leaking. Find its cap and a roll of repair tape."
   elif cap_collected and not cap_installed:
    cap_installed=true
    $Tank/InstalledCap.show()
    $Tank/MainLeak.hide()
    story.text="The cap is back. The crack still needs the tape."
   elif tape_collected and not tape_installed:
    tape_installed=true
    $Tank/Patch.show()
    $Tank/CrackLeak.hide()
    story.text="The crack is covered."
   else:story.text="Bring the missing cap and repair tape back here."
   if cap_installed and tape_installed:recover()
  "branch":
   unlocked=true
   clock=0
   var tw=create_tween()
   tw.tween_property($Branch,"position",$ReleaseRock.position+Vector3(0,.08,0),.35)
   tw.parallel().tween_property($Branch,"rotation:y",1.4,.35)
   # Lifted obstruction leaves the log path; it no longer collides or hangs in air.
   for body in $Branch.find_children("*","CollisionShape3D",true,false):body.set_deferred("disabled",true)
   tw.tween_callback($Branch.hide)
   story.text="The log is free. Both logs pause together at the crossing."
  "bark":
   bark_collected=true
   _hide_collectible($BarkPickup)
   story.text="A piece of bark. It could bridge the gap on the east route."
  "socket":
   bark_placed=true
   $BarkSocket/Art.show()
   $BarkSocket/CollisionShape3D.set_deferred("disabled",false)
   story.text="The stones hold the bark in place."
  "cap":
   cap_collected=true
   _hide_collectible($CapCarrier/Cap)
   story.text="Found the cap. Return by the logs when they meet."
  "tape":
   tape_collected=true
   _hide_collectible($Tape)
   story.text="Found the repair tape. The bark bridge stays in place for your return."
 _refresh_interaction_prompt()
func recover():
 if finished:return
 finished=true
 $HUD/Fade.show()
 $HUD/Fade/Caption.text="Some time later…"
 frog.enabled=false
 await get_tree().create_timer(2).timeout
 $Water.material_override.set_shader_parameter("recovery",1.0)
 for path in ["Shore/ShoreMesh","Hub/Earth","TapeIsland/Earth"]:
  get_node(path).material_override.set_shader_parameter("recovery",1.0)
 if has_node("RecoveryVisuals"):$RecoveryVisuals.show()
 if has_node("Spill"):$Spill.hide()
 for mesh in $Plants.find_children("*","MeshInstance3D",true,false):
  for surface in mesh.mesh.get_surface_count():
   var paint=mesh.get_surface_override_material(surface)
   if paint is ShaderMaterial and paint.shader==preload("res://maps/frog/hope/nature.gdshader"):
    var tint:Color=paint.get_shader_parameter("tint")
    if tint.g>tint.r:
     paint=paint.duplicate()
     paint.set_shader_parameter("tint",tint.lerp(Color("6f9856"),.16))
     mesh.set_surface_override_material(surface,paint)
 $HUD/Fade.hide()
 frog.enabled=active
 story.text="The leaking has stopped. Recovery has begun. A hop toward hope."
 completed.emit()
func cycle(t:float)->float:
 var phase=fposmod(t,12)
 if phase<4.5:return phase/4.5
 if phase<7.5:return 1.0
 return 1-(phase-7.5)/4.5
func _physics_process(delta):
 cap_clock+=delta
 if unlocked:clock+=delta
 var factor=cycle(clock) if unlocked else 0.0
 $L1.position=Vector3(lerpf(2.55,1.4,factor),5.76,4.5)
 $L2.position=Vector3(1.4,5.76,lerpf(2.05,3.72,factor))
 var c=fposmod(cap_clock,8)
 var a=0.0 if c<1 else ((c-1)/3 if c<4 else (1.0 if c<5 else 1-(c-5)/3))
 $CapCarrier.position=Vector3(lerpf(1.4,2.03,a),5.72,1.09)
 for id in sinking:
  var pad=get_node(id)
  if frog.last_surface==pad and sinking[id]<0:sinking[id]=0
  if sinking[id]>=0:
   sinking[id]+=delta
   pad.position.y=5.76-clampf((sinking[id]-.85)*.17,0,.25)
   if sinking[id]>2.5 and frog.global_position.distance_to(pad.global_position)>.55:sinking[id]=-1
  else:pad.position.y=move_toward(pad.position.y,5.76,.13*delta)
 if not active:return
 cooldown=maxf(0,cooldown-delta)
 var local=to_local(frog.global_position)
 if cooldown<=0 and ((Geometry2D.is_point_in_polygon(Vector2(local.x,local.z),$Water.get_meta("water_boundary",PackedVector2Array(POND))) and local.y<5.55) or local.y<4.8):
  frog.restore(get_node(checkpoint).global_position+Vector3(0,.03,0))
  cooldown=.6
  story.text="Back to your checkpoint. Your items and progress are safe."
 if frog.is_on_floor():
  for id in ["Hub","CapRock","TapeIsland"]:
   if frog.last_surface==get_node(id):checkpoint=id
 _refresh_interaction_prompt()
 task.text="A HOP TO HOPE\nCap: %s\nTape: %s\nBarrel: %s"%["found" if cap_collected else "missing","found" if tape_collected else "missing","repaired" if finished else "leaking"]
func layout_hud():
 var viewport_size=get_viewport().get_visible_rect().size
 var height=viewport_size.y
 $HUD/Fade.position=Vector2.ZERO
 $HUD/Fade.size=viewport_size
 $HUD/Fade/Caption.position=Vector2.ZERO
 $HUD/Fade/Caption.size=viewport_size
 controls.position=Vector2(22,height-65)
 prompt.position=Vector2(22,height-125)
 story.position=Vector2(22,125)
 task.position=Vector2(22,20)
func _process(delta):
 if not active:return
 if story.text!=last_hint:
  last_hint=story.text
  hint_time=6.0
 hint_time=maxf(0,hint_time-delta)
 story.visible=hint_time>0 and story.text!=""
