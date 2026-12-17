class_name Hero2D
extends CharacterBody2D

signal died
signal attacked
signal jumped

const GRAVITY := 2200.0
const SWING_TIME := 0.34
const SWING_COOLDOWN := 0.5

var speed := 320.0
var jump_v := -780.0
var max_hearts := 3
var hearts := 3
var reach := 56.0
var facing := 1.0
var frozen := false

var coyote := 0.0
var jump_buffer := 0.0
var invuln := 0.0
var swing_t := 0.0
var swing_cd := 0.0
var walk_t := 0.0

var in_left := false
var in_right := false
var in_jump := false
var in_attack := false
var prev_jump := false
var prev_attack := false

var root: Node2D
var legs: Array = []
var hoe: Node2D
var robe: Polygon2D


func _ready() -> void:
    _build()


func apply_stats(cfg: Dictionary) -> void:
    speed = 320.0 * float(cfg.get("speed", 7.0)) / 7.0
    jump_v = -780.0 * float(cfg.get("jump", 9.6)) / 9.6
    max_hearts = int(cfg.get("hearts", 3))
    hearts = max_hearts
    reach = 56.0 * float(cfg.get("reach", 1.5)) / 1.5
    if robe != null:
        robe.color = cfg.get("body", Color(0.95, 0.95, 0.9))


func _build() -> void:
    var cs := CollisionShape2D.new()
    var sh := RectangleShape2D.new()
    sh.size = Vector2(30, 62)
    cs.shape = sh
    cs.position = Vector2(0, -31)
    add_child(cs)

    root = Node2D.new()
    add_child(root)

    for i in range(2):
        var leg := Shapes.rect(root, Vector2(9, 16), Vector2(-8 + i * 16, -8), Color(0.35, 0.26, 0.18), 1.6)
        legs.append(leg)

    robe = Shapes.poly(root, [Vector2(-13, -56), Vector2(13, -56), Vector2(23, -5), Vector2(-23, -5)], Vector2.ZERO, Color(0.99, 0.97, 0.92), 2.2)
    Shapes.poly(root, [Vector2(-11, -32), Vector2(11, -32), Vector2(12, -22), Vector2(-12, -22)], Vector2.ZERO, Color(0.9, 0.24, 0.2), 1.4)
    Shapes.circle(root, 13, Vector2(0, -68), Color(0.85, 0.62, 0.42), 2.0)
    Shapes.circle(root, 2.4, Vector2(-4.5, -70), Color(0.12, 0.09, 0.07))
    Shapes.circle(root, 2.4, Vector2(4.5, -70), Color(0.12, 0.09, 0.07))
    Shapes.rect(root, Vector2(15, 3.2), Vector2(0, -62), Color(0.14, 0.1, 0.07))
    Shapes.circle(root, 12.5, Vector2(0, -81), Color(0.99, 0.99, 0.97), 1.8)
    Shapes.rect(root, Vector2(15, 6), Vector2(0, -88), Color(0.96, 0.96, 0.93), 1.4)
    Shapes.rect(root, Vector2(7, 22), Vector2(-16, -40), Color(0.85, 0.62, 0.42), 1.6)
    Shapes.rect(root, Vector2(7, 22), Vector2(16, -40), Color(0.85, 0.62, 0.42), 1.6)

    hoe = Node2D.new()
    hoe.position = Vector2(13, -46)
    root.add_child(hoe)
    Shapes.rect(hoe, Vector2(5, 58), Vector2(0, 17), Color(0.62, 0.42, 0.22), 1.6)
    Shapes.rect(hoe, Vector2(19, 8), Vector2(6, -11), Color(0.72, 0.74, 0.78), 1.6)


func is_swinging() -> bool:
    return swing_t > 0.0


func hurt() -> bool:
    if invuln > 0.0 or frozen:
        return false
    hearts -= 1
    invuln = 1.3
    if hearts <= 0:
        hearts = 0
        frozen = true
        died.emit()
    return true


func reset_at(pos: Vector2) -> void:
    position = pos
    velocity = Vector2.ZERO
    invuln = 0.8


func _physics_process(dt: float) -> void:
    var now_jump := Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W) or in_jump
    var now_attack := Input.is_key_pressed(KEY_X) or Input.is_key_pressed(KEY_J) or in_attack
    if now_jump and not prev_jump:
        jump_buffer = 0.14
    if now_attack and not prev_attack and swing_cd <= 0.0:
        swing_t = SWING_TIME
        swing_cd = SWING_COOLDOWN
        attacked.emit()
    prev_jump = now_jump
    prev_attack = now_attack

    var dir := 0.0
    if not frozen:
        if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D) or in_right:
            dir += 1.0
        if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A) or in_left:
            dir -= 1.0
    if dir != 0.0:
        facing = signf(dir)
        if root != null:
            root.scale = Vector2(facing, 1.0)

    velocity.x = dir * speed

    if is_on_floor():
        coyote = 0.1
    else:
        coyote -= dt

    jump_buffer -= dt
    if jump_buffer > 0.0 and coyote > 0.0 and not frozen:
        velocity.y = jump_v
        jump_buffer = 0.0
        coyote = 0.0
        jumped.emit()

    if not is_on_floor():
        velocity.y += GRAVITY * dt
    elif velocity.y > 0.0:
        velocity.y = 0.0

    move_and_slide()

    invuln = maxf(0.0, invuln - dt)
    swing_cd = maxf(0.0, swing_cd - dt)
    swing_t = maxf(0.0, swing_t - dt)


func _process(dt: float) -> void:
    if root == null:
        return
    var moving := absf(velocity.x) > 20.0 and is_on_floor()
    walk_t += dt * (12.0 if moving else 3.0)
    root.position.y = (-absf(sin(walk_t)) * 3.0) if moving else 0.0
    if legs.size() == 2:
        legs[0].rotation = (sin(walk_t) * 0.5) if moving else 0.0
        legs[1].rotation = (-sin(walk_t) * 0.5) if moving else 0.0
    var target := -0.4
    if swing_t > 0.0:
        var k := 1.0 - (swing_t / SWING_TIME)
        target = -1.6 + sin(k * PI) * 2.4
    hoe.rotation = lerpf(hoe.rotation, target, clampf(dt * 20.0, 0.0, 1.0))
    visible = true if invuln <= 0.0 else (int(invuln * 16.0) % 2 == 0)
