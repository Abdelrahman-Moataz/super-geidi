class_name Shapes

const INK := Color(0.16, 0.12, 0.09)


static func rect(parent: Node, size: Vector2, pos: Vector2, color: Color, outline := 0.0) -> Polygon2D:
    if outline > 0.0:
        rect(parent, size + Vector2(outline, outline) * 2.0, pos, INK, 0.0)
    var p := Polygon2D.new()
    var h := size * 0.5
    p.polygon = PackedVector2Array([Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)])
    p.color = color
    p.position = pos
    parent.add_child(p)
    return p


static func circle(parent: Node, radius: float, pos: Vector2, color: Color, outline := 0.0, segs := 18) -> Polygon2D:
    if outline > 0.0:
        circle(parent, radius + outline, pos, INK, 0.0, segs)
    var pts := PackedVector2Array()
    for i in range(segs):
        var a := TAU * float(i) / float(segs)
        pts.append(Vector2(cos(a), sin(a)) * radius)
    var p := Polygon2D.new()
    p.polygon = pts
    p.color = color
    p.position = pos
    parent.add_child(p)
    return p


static func poly(parent: Node, pts: Array, pos: Vector2, color: Color, outline := 0.0) -> Polygon2D:
    if outline > 0.0:
        var c := Vector2.ZERO
        for v in pts:
            c += v
        c /= float(pts.size())
        var big := []
        for v in pts:
            var dirv: Vector2 = (v - c)
            if dirv.length() > 0.01:
                big.append(v + dirv.normalized() * outline)
            else:
                big.append(v)
        poly(parent, big, pos, INK, 0.0)
    var p := Polygon2D.new()
    var arr := PackedVector2Array()
    for v in pts:
        arr.append(v)
    p.polygon = arr
    p.color = color
    p.position = pos
    parent.add_child(p)
    return p
