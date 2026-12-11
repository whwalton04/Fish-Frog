extends Node3D

const GameBindings := preload("res://ui/game_bindings.gd")

signal activated
signal deactivated
signal completed
## Ticked off on the Checklist when the barrel is mended, if it's there.
@export var checklist_item:=""
## Seconds after the barrel is mended before the island team takes over again.
@export var return_delay:=4.0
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
# Over what E would act on, hand-drawn like a Talker's, while it's in reach.
const InkMarker = preload("res://ui/ink_marker.gd")
const MARK_FONT = preload("res://assets/fonts/ShantellSans.ttf")
var interact_mark:InkMarker
var previous_player:Node
var previous_control:Node
var previous_mouse:int
@onready var frog=$Frog
func _ready():
 process_physics_priority=2
 interact_mark=InkMarker.new(MARK_FONT)
 interact_mark.name="InteractMark"
 interact_mark.text=GameBindings.key_name("interact")
 GameMenu.bindings_changed.connect(func(): interact_mark.text=GameBindings.key_name("interact"))
 interact_mark.pixel_size=0.0018
 interact_mark.no_depth_test=true
 interact_mark.visible=false
 add_child(interact_mark)
 # The "Some time later…" card, in the hand-drawn lettering.
 $HUD/Fade/Caption.add_theme_font_override("font",ChecklistItem.ink_font(MARK_FONT))
 $HUD/Fade/Caption.material=preload("res://maps/letter_boil.tres")
 $HUD/Fade/Caption.add_theme_color_override("font_outline_color",ChecklistItem.SHADOW)
 $HUD/Fade/Caption.add_theme_constant_override("outline_size",8)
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
 if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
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
 previous_mouse=Input.mouse_mode
 Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
 active=true
 frog.enabled=true
 frog.camera.make_current()
 $HUD.show()
 activated.emit()
 return true
func deactivate():
 if not active:return
 active=false
 frog.enabled=false
 frog.velocity=Vector3.ZERO
 interact_mark.hide()
 $HUD.hide()
 if is_instance_valid(previous_player):
  if is_instance_valid(previous_control) and previous_control.has_method("set_controlled"):previous_control.set_controlled(true)
  previous_player.get_node("CameraRig").set_process_unhandled_input(true)
  previous_player.get_node("CameraRig").make_current()
  previous_player.active=true
 Input.mouse_mode=previous_mouse
 deactivated.emit()
# Reach is measured from the frog's chest to the actual visible surface, not the
# object's pivot or its solid collider. The frog body is 0.32 m wide: 0.45 m is ~1.4 lengths.
const INTERACTION_REACH=0.45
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
const INTERACTION_NODES={"tank":"Tank/Barrel/Shell","branch":"Branch/OriginalForkedBranch","bark":"BarkPickup/Art","socket":"BarkSocket/Art","cap":"CapCarrier/Cap/Art","tape":"Tape/Art"}
func _refresh_interaction_prompt():
 var t=target()
 interact_mark.visible=t!=""
 if t=="":return
 var mesh:VisualInstance3D=get_node(INTERACTION_NODES[t])
 var box:AABB=mesh.global_transform*mesh.get_aabb()
 var bob=sin(Time.get_ticks_msec()/1000.0*2.5)*.012
 interact_mark.global_position=Vector3(box.get_center().x,box.end.y+.1+bob,box.get_center().z)
func _unhandled_key_input(event):
 if active and event.is_action_pressed("interact"):
  interact()
  get_viewport().set_input_as_handled()
func interact():
 match target():
  "tank":
   if not inspected:
    inspected=true
   elif cap_collected and not cap_installed:
    cap_installed=true
    $Tank/InstalledCap.show()
    $Tank/MainLeak.hide()
   elif tape_collected and not tape_installed:
    tape_installed=true
    $Tank/Patch.show()
    $Tank/CrackLeak.hide()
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
  "bark":
   bark_collected=true
   _hide_collectible($BarkPickup)
  "socket":
   bark_placed=true
   $BarkSocket/Art.show()
   $BarkSocket/CollisionShape3D.set_deferred("disabled",false)
  "cap":
   cap_collected=true
   _hide_collectible($CapCarrier/Cap)
  "tape":
   tape_collected=true
   _hide_collectible($Tape)
 _refresh_interaction_prompt()
func recover():
 if finished:return
 finished=true
 $HUD/Fade.show()
 $HUD/Fade/Caption.text="Some time later…"
 frog.enabled=false
 await get_tree().create_timer(2, false).timeout
 _show_recovery()
 $HUD/Fade.hide()
 frog.enabled=active
 var checklist=get_node_or_null("/root/Checklist")
 if checklist and checklist_item!="":checklist.check_item(StringName(checklist_item))
 completed.emit()
 # Back to the island team, where the frog was met.
 if is_instance_valid(previous_player):
  await get_tree().create_timer(return_delay, false).timeout
  deactivate()
func _show_recovery():
 for path in ["Water","Shore/ShoreMesh","Hub/Earth","TapeIsland/Earth"]:
  var mesh=get_node(path)
  mesh.material_override=mesh.material_override.duplicate()
  mesh.material_override.set_shader_parameter("recovery",1.0)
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
 if frog.is_on_floor():
  for id in ["Hub","CapRock","TapeIsland"]:
   if frog.last_surface==get_node(id):checkpoint=id
 _refresh_interaction_prompt()
func layout_hud():
 var viewport_size=get_viewport().get_visible_rect().size
 $HUD/Fade.position=Vector2.ZERO
 $HUD/Fade.size=viewport_size
 $HUD/Fade/Caption.position=Vector2.ZERO
 $HUD/Fade/Caption.size=viewport_size

const SAVED_TASKS = ["unlocked","bark_collected","bark_placed","cap_collected","tape_collected",
 "cap_installed","tape_installed","inspected","finished"]

func checkpoint_state()->Dictionary:
 var result={"checkpoint":checkpoint}
 for key in SAVED_TASKS:result[key]=get(key)
 return result

func restore_checkpoint(state:Dictionary):
 for key in SAVED_TASKS:set(key,state.get(key,false)==true)
 if state.get("checkpoint") in ["Spawn","Hub","CapRock","TapeIsland"]:
  checkpoint=state.checkpoint
 frog.restore(get_node(checkpoint).global_position+Vector3.UP*.03)
 if unlocked:_hide_collectible($Branch)
 if bark_collected:_hide_collectible($BarkPickup)
 if cap_collected:_hide_collectible($CapCarrier/Cap)
 if tape_collected:_hide_collectible($Tape)
 if bark_placed:
  $BarkSocket/Art.show()
  $BarkSocket/CollisionShape3D.set_deferred("disabled",false)
 if cap_installed:
  $Tank/InstalledCap.show()
  $Tank/MainLeak.hide()
 if tape_installed:
  $Tank/Patch.show()
  $Tank/CrackLeak.hide()
 if finished:_show_recovery()
