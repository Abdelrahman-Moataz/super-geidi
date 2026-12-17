class_name Insect2D
extends Node2D

var kind := "ant"
var hp := 1
var alive := true
var dir := 1.0
var lo := -100.0
var hi := 100.0
var speed := 90.0
var body_y := -14.0
var body_h := 14.0
var t := 0.0
var hit_cd := 0.0
var base_y := 0.0
var root: Node2D
var wings: Array = []


func setup(kind_: String, lo_: float, hi_: float, spd: float, at: Vector2) -> void:
    kind = kind_
    lo = lo_
    hi = hi_
    speed = spd
    position = at
    base_y = at.y
    match kind:
        "ant":
            hp = 1
            body_y = -12.0
            body_h = 12.0
        "hopper":
            hp = 1
            body_y = -14.0
            body_h = 14.0
        "bee":
            hp = 1
            body_y = -18.0
            body_h = 14.0
        "beetle":
            hp = 2
            body_y = -13.0
            body_h = 13.0
    _build()


func _build() -> void:
    root = Node2D.new()
    add_child(root)
    match kind:
        "ant":
            Shapes.rect(root, Vector2(30, 16), Vector2(0, -11), Color(0.44, 0.2, 0.12), 1.8)
            Shapes.circle(root, 9, Vector2(17, -12), Color(0.52, 0.24, 0.14), 1.8)
            Shapes.circle(root, 8, Vector2(-16, -12), Color(0.32, 0.15, 0.1), 1.8)
            for i in range(3):
                Shapes.rect(root, Vector2(3, 12), Vector2(-8 + i * 8, -3), Color(0.17, 0.11, 0.08))
            Shapes.rect(root, Vector2(12, 2), Vector2(26, -20), Color(0.17, 0.11, 0.08))
            Shapes.circle(root, 2.6, Vector2(20, -15), Color(1.0, 0.96, 0.85))
        "hopper":
            Shapes.rect(root, Vector2(34, 14), Vector2(0, -14), Color(0.44, 0.86, 0.3), 1.8)
            Shapes.circle(root, 10, Vector2(18, -18), Color(0.52, 0.92, 0.34), 1.8)
            Shapes.circle(root, 3, Vector2(22, -20), Color(0.15, 0.2, 0.1))
            Shapes.rect(root, Vector2(22, 5), Vector2(-14, -6), Color(0.32, 0.56, 0.22))
            Shapes.rect(root, Vector2(4, 14), Vector2(-20, -14), Color(0.32, 0.56, 0.22))
        "bee":
            Shapes.circle(root, 14, Vector2.ZERO, Color(1.0, 0.82, 0.1), 2.0)
            Shapes.rect(root, Vector2(5, 22), Vector2(-4, 0), Color(0.16, 0.13, 0.1))
            Shapes.rect(root, Vector2(5, 20), Vector2(5, 0), Color(0.16, 0.13, 0.1))
            var w1 := Shapes.rect(root, Vector2(16, 6), Vector2(0, -12), Color(0.86, 0.92, 0.98))
            wings = [w1]
            Shapes.circle(root, 3, Vector2(14, -3), Color(0.12, 0.1, 0.08))
        "beetle":
            Shapes.circle(root, 15, Vector2(0, -13), Color(0.34, 0.3, 0.78), 2.0)
            Shapes.rect(root, Vector2(3, 26), Vector2(0, -13), Color(0.13, 0.16, 0.26))
            Shapes.circle(root, 8, Vector2(16, -12), Color(0.26, 0.22, 0.66), 1.8)
            Shapes.rect(root, Vector2(10, 3), Vector2(23, -16), Color(0.1, 0.1, 0.14))
            for i in range(3):
                Shapes.rect(root, Vector2(3, 10), Vector2(-8 + i * 8, -3), Color(0.1, 0.1, 0.14))


func hit(dmg: int) -> bool:
    if not alive or hit_cd > 0.0:
        return false
    hit_cd = 0.22
    hp -= dmg
    if hp <= 0:
        _die()
        return true
    var tw := create_tween()
    tw.tween_property(root, "scale", Vector2(1.15, 0.85), 0.08)
    tw.tween_property(root, "scale", Vector2.ONE, 0.08)
    return true


func _die() -> void:
    alive = false
    var tw := create_tween()
    tw.tween_property(root, "scale", Vector2(1.3, 0.1), 0.16)
    tw.tween_interval(0.08)
    tw.tween_callback(queue_free)


func _process(dt: float) -> void:
    if not alive:
        return
    t += dt
    hit_cd = maxf(0.0, hit_cd - dt)
    match kind:
        "ant", "beetle":
            position.x += dir * speed * dt
            if position.x > hi:
                dir = -1.0
            elif position.x < lo:
                dir = 1.0
            if root != null:
                root.scale.x = absf(root.scale.x) * (1.0 if dir > 0.0 else -1.0)
                root.position.y = -absf(sin(t * 9.0)) * 2.0
        "hopper":
            position.x += dir * speed * dt
            if position.x > hi:
                dir = -1.0
            elif position.x < lo:
                dir = 1.0
            position.y = base_y - absf(sin(t * 3.2)) * 70.0
            if root != null:
                root.scale.x = absf(root.scale.x) * (1.0 if dir > 0.0 else -1.0)
        "bee":
            position.x += dir * speed * dt
            if position.x > hi:
                dir = -1.0
            elif position.x < lo:
                dir = 1.0
            position.y = base_y + sin(t * 3.0) * 22.0
            if root != null:
                root.scale.x = absf(root.scale.x) * (1.0 if dir > 0.0 else -1.0)
                for w in wings:
                    w.rotation = sin(t * 40.0) * 0.5
