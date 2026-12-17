extends Node2D

const LEVEL_NAME := "الحقل ١"
const FRAME_DIR := "/tmp/frames"
const GROUND_Y := 560.0

var hero: Hero2D
var cam: Camera2D
var hud: Hud
var shop: ShopScreen

var insects: Array = []
var coins: Array = []
var damage_taken := 0
var straw_gained := 0
var finished := false
var respawn_point := Vector2(-150, 560.0 - 70.0)
var autoplay := false
var capture := false
var frame_i := 0
var auto_jump := 0.0
var auto_attack := 0.0
var t := 0.0
var sfx := {}
var voice := {}
var voice_last := {}
var milestone_done := false
const VOICE_FILES := {
    "voice_jump": "res://assets/voice/voice_jump.wav",
    "voice_attack": "res://assets/voice/voice_attack.wav",
    "voice_straw": "res://assets/voice/voice_straw.wav",
    "voice_stomp": "res://assets/voice/voice_stomp.wav",
    "voice_win": "res://assets/voice/voice_win.wav",
    "voice_hurt": "res://assets/voice/voice_hurt.wav",
    "voice_milestone": "res://assets/voice/voice_milestone.wav",
}
const VOICE_GAIN := {"voice_jump": -1.0, "voice_attack": 0.0, "voice_straw": -2.0, "voice_stomp": -1.0, "voice_win": 0.0, "voice_hurt": -3.0, "voice_milestone": -2.0}
const VOICE_COOLDOWN := {"jump": 0.7, "attack": 0.5, "straw": 4.0, "stomp": 1.5, "win": 0.0, "hurt": 3.0, "milestone": 60.0}
var fg_layer: CanvasLayer
var home: Home
var level_select: LevelSelect
var playing := false
var level_index := 0
var level_data := {}
var pal := {}
var props := {}
var hills_style := "round"
var probe := false


func _ready() -> void:
    Save.load_save()
    var env_lv := OS.get_environment("SG_LEVEL")
    level_index = clampi(int(env_lv) if env_lv != "" else int(Save.level), 0, Levels.TOTAL - 1)
    var land_def := Lands.land(Lands.land_of_level(level_index))
    pal = land_def["pal"]
    props = land_def["props"]
    hills_style = str(land_def.get("hills_style", "round"))
    level_data = Levels.build(level_index)
    autoplay = OS.get_environment("SG_AUTOPLAY") == "1"
    capture = OS.get_environment("SG_CAPTURE") == "1"
    probe = OS.get_environment("SG_PROBE") == "1"
    if capture:
        DirAccess.make_dir_recursive_absolute(FRAME_DIR)
    _make_audio()
    _make_sky()
    _make_foreground()
    _build_level()
    _spawn_hero()
    _make_camera()
    _make_ui()
    _show_home()
    if Save.autostart:
        Save.autostart = false
        _start_level()
    if autoplay:
        _start_level()
    var demo := OS.get_environment("SG_DEMOSAVE")
    if demo != "":
        _demo_save(int(demo))
    if OS.get_environment("SG_SCREEN") == "levels":
        level_select.open_select()


func _demo_save(n: int) -> void:
    var stars_seq := [3, 2, 3, 1, 3, 2, 3, 2]
    Save.best.clear()
    for i in range(n):
        Save.best[str(i)] = stars_seq[i % stars_seq.size()]
    Save.level = n
    Save.straw = 148
    Save.persist()


func _make_audio() -> void:
    for n in ["jump", "hoe", "straw", "stomp", "hurt", "win"]:
        var p := AudioStreamPlayer.new()
        p.stream = load("res://assets/sfx/%s.wav" % n)
        if p.stream == null:
            push_error("missing sfx: " + n)
        p.volume_db = -4.0
        add_child(p)
        sfx[n] = p
    for v in VOICE_FILES.keys():
        var path: String = VOICE_FILES[v]
        if not ResourceLoader.exists(path):
            continue
        var vp := AudioStreamPlayer.new()
        vp.stream = load(path)
        vp.volume_db = float(VOICE_GAIN.get(v, 0.0))
        add_child(vp)
        voice[v] = vp


func _say(slot: String) -> void:
    var key := "voice_" + slot
    if not voice.has(key):
        return
    var now := float(Time.get_ticks_msec()) / 1000.0
    var last := float(voice_last.get(key, -999.0))
    var cd := float(VOICE_COOLDOWN.get(slot, 1.0))
    if now - last < cd:
        return
    voice_last[key] = now
    var p: AudioStreamPlayer = voice[key]
    if p != null:
        p.play()


func _play(n: String) -> void:
    if sfx.has(n):
        var p: AudioStreamPlayer = sfx[n]
        if p != null:
            p.play()


func _c(key: String, fallback: Color) -> Color:
    if pal.has(key):
        return pal[key]
    return fallback


func _make_sky() -> void:
    var layer := CanvasLayer.new()
    layer.layer = -10
    add_child(layer)
    var top := _c("sky_top", Color(0.24, 0.52, 0.92))
    var bottom := _c("sky_bottom", Color(1.0, 0.96, 0.8))
    var bands := 40
    var h := 720.0 / float(bands)
    for i in range(bands):
        var k := float(i) / float(bands - 1)
        var col := top.lerp(bottom, k * k * 0.85 + k * 0.15)
        var r := ColorRect.new()
        r.color = col
        r.position = Vector2(0, float(i) * h)
        r.size = Vector2(1280, h + 1.0)
        layer.add_child(r)
    Shapes.circle(layer, 76, Vector2(1050, 132), Color(1.0, 0.97, 0.8, 0.5))
    Shapes.circle(layer, 58, Vector2(1050, 132), Color(1.0, 0.99, 0.9))


func _make_foreground() -> void:
    fg_layer = CanvasLayer.new()
    fg_layer.layer = 1
    add_child(fg_layer)
    var base := ColorRect.new()
    base.color = _c("grass_dark", Color(0.22, 0.4, 0.16)).darkened(0.25)
    base.position = Vector2(-40, 604)
    base.size = Vector2(1400, 130)
    fg_layer.add_child(base)
    var x := -40.0
    while x < 1380.0:
        var h := 34.0 + float(int(absf(x) * 17.0) % 40)
        var col := _c("grass_dark", Color(0.24, 0.44, 0.18)).darkened(0.15)
        if int(absf(x)) % 3 == 0:
            col = col.darkened(0.2)
        Shapes.poly(fg_layer, [Vector2(-16, 0), Vector2(0, -h), Vector2(16, 0)], Vector2(x, 646), col)
        x += 34.0


func _grass_blades(x0: float, x1: float) -> void:
    var x := x0
    var light := _c("grass", Color(0.5, 0.76, 0.3))
    var dark := _c("grass_dark", Color(0.4, 0.62, 0.24))
    while x < x1:
        var h := 7.0 + float(int(absf(x) * 7.0) % 9)
        var lean := 3.0 if int(absf(x)) % 2 == 0 else -3.0
        var col := light if int(absf(x)) % 5 != 0 else dark
        Shapes.poly(self, [Vector2(-3, 0), Vector2(lean, -h), Vector2(3, 0)], Vector2(x, GROUND_Y + 2), col)
        x += 13.0


func _ground(x0: float, x1: float) -> void:
    var w := x1 - x0
    var mid := (x0 + x1) * 0.5
    var soil := _c("soil", Color(0.52, 0.36, 0.23))
    var soil_dark := _c("soil_dark", Color(0.44, 0.29, 0.18))
    Shapes.rect(self, Vector2(w, 620), Vector2(mid, GROUND_Y + 330), soil)
    Shapes.rect(self, Vector2(w, 220), Vector2(mid, GROUND_Y + 540), soil_dark)
    for r in range(5):
        Shapes.rect(self, Vector2(w, 3), Vector2(mid, GROUND_Y + 52 + r * 44), soil.darkened(0.12))
    var i := 0
    while i < int(w / 26.0):
        var px := x0 + 14 + i * 26
        var py := GROUND_Y + 34 + float((i * 53) % 380)
        Shapes.rect(self, Vector2(10, 6), Vector2(px, py), soil.darkened(0.18))
        Shapes.rect(self, Vector2(6, 4), Vector2(px + 12, py + 14), soil.lightened(0.14))
        if i % 3 == 0:
            Shapes.circle(self, 4, Vector2(px + 5, py + 30), soil.darkened(0.3))
        if i % 7 == 0:
            Shapes.circle(self, 6, Vector2(px + 9, py + 60), Color(0.62, 0.58, 0.48))
        i += 1
    Shapes.rect(self, Vector2(w, 22), Vector2(mid, GROUND_Y + 11), _c("grass", Color(0.5, 0.76, 0.3)))
    Shapes.rect(self, Vector2(w, 7), Vector2(mid, GROUND_Y + 24), _c("grass_dark", Color(0.4, 0.62, 0.24)))
    _grass_blades(x0, x1)
    var sb := StaticBody2D.new()
    var cs := CollisionShape2D.new()
    var sh := RectangleShape2D.new()
    sh.size = Vector2(w, 60)
    cs.shape = sh
    cs.position = Vector2(mid, GROUND_Y + 30)
    sb.add_child(cs)
    add_child(sb)


func _water(x0: float, x1: float) -> void:
    var mid := (x0 + x1) * 0.5
    var w := x1 - x0
    var wcol := _c("water", Color(0.14, 0.4, 0.6))
    var wtop := _c("water_top", Color(0.6, 0.86, 0.94))
    var soil_dark := _c("soil_dark", Color(0.44, 0.29, 0.18))
    var grass := _c("grass", Color(0.5, 0.76, 0.3))
    var grass_dark := _c("grass_dark", Color(0.4, 0.62, 0.24))
    var lip := GROUND_Y + 32.0
    var wall := 14.0

    # The hole: dark trench soil fills the gap from the ground lip down.
    Shapes.rect(self, Vector2(w, 360), Vector2(mid, GROUND_Y + 180), soil_dark.darkened(0.5))
    # Cut walls: lighter earth showing the thickness of the bank on each side.
    Shapes.rect(self, Vector2(wall, 360), Vector2(x0 + wall * 0.5, GROUND_Y + 180), soil_dark)
    Shapes.rect(self, Vector2(wall, 360), Vector2(x1 - wall * 0.5, GROUND_Y + 180), soil_dark.darkened(0.15))

    # Water inside the walls, its surface below the lip so the cut reads as a cut.
    var ww := w - wall * 2.0
    var wmid := (x0 + x1) * 0.5
    Shapes.rect(self, Vector2(ww, 340), Vector2(wmid, lip + 170), wcol)
    Shapes.rect(self, Vector2(ww, 10), Vector2(wmid, lip), wtop)
    Shapes.rect(self, Vector2(ww, 3), Vector2(wmid, lip + 14), wtop.darkened(0.12))
    var k := 0
    var rx := x0 + wall + 6.0
    while rx < x1 - wall - 20.0:
        var rw := 18.0 + float((k * 13) % 26)
        Shapes.rect(self, Vector2(rw, 3), Vector2(rx + rw * 0.5, lip + 30 + float((k * 29) % 90)), wcol.lightened(0.34))
        rx += 26.0
        k += 1

    # Banks: a grass lip overhanging the cut edge, then reeds rooted on it.
    for side in [-1.0, 1.0]:
        var ex := x0 if side < 0.0 else x1
        Shapes.rect(self, Vector2(30, 14), Vector2(ex + side * 8.0, GROUND_Y + 1), grass)
        Shapes.rect(self, Vector2(30, 6), Vector2(ex + side * 8.0, GROUND_Y + 9), grass_dark)
        var j := 0
        while j < 4:
            var h := 24.0 + float((int(ex) + j * 7) % 18)
            var lean := 5.0 if j % 2 == 0 else -5.0
            Shapes.poly(self, [Vector2(-3, 0), Vector2(lean, -h), Vector2(3, 0)], Vector2(ex + side * (6.0 + j * 6.0), GROUND_Y), _c("reed", Color(0.84, 0.76, 0.46)).darkened(0.2))
            j += 1


func _platform(x: float, y: float, w: float) -> void:
    var pc := _c("platform", Color(0.96, 0.78, 0.28))
    Shapes.rect(self, Vector2(w, 34), Vector2(x, y), pc, 2.0)
    Shapes.rect(self, Vector2(w, 8), Vector2(x, y - 18), pc.lightened(0.3))
    var i := 0
    while i < int(w / 9.0):
        Shapes.rect(self, Vector2(2, 26), Vector2(x - w * 0.5 + 6 + i * 9, y + 2), pc.darkened(0.18))
        i += 1
    Shapes.rect(self, Vector2(w, 5), Vector2(x, y - 4), pc.darkened(0.45))
    var sb := StaticBody2D.new()
    var cs := CollisionShape2D.new()
    var sh := RectangleShape2D.new()
    sh.size = Vector2(w, 34)
    cs.shape = sh
    sb.add_child(cs)
    sb.position = Vector2(x, y)
    add_child(sb)


func _coin(x: float, y: float) -> void:
    var c := Node2D.new()
    c.position = Vector2(x, y)
    add_child(c)
    var disc := Shapes.circle(c, 13, Vector2.ZERO, Color(1.0, 0.85, 0.15), 1.8)
    Shapes.circle(c, 7, Vector2.ZERO, Color(1.0, 0.95, 0.6))
    c.set_meta("disc", disc)
    coins.append(c)


func _palm(x: float, h: float, sc := 1.0) -> void:
    Shapes.rect(self, Vector2(13 * sc, h), Vector2(x, GROUND_Y - h * 0.5), Color(0.5, 0.38, 0.24))
    var i := 0
    while i < int(h / 16.0):
        Shapes.rect(self, Vector2(15 * sc, 2), Vector2(x, GROUND_Y - 8 - i * 16), Color(0.42, 0.31, 0.2))
        i += 1
    var top := Vector2(x, GROUND_Y - h)
    var frond := _c("frond", Color(0.24, 0.56, 0.26))
    for a in [-2.6, -2.0, -1.4, -0.8, -0.2, 0.4, 1.0, 1.6, 2.2, 2.8]:
        var dirv := Vector2(sin(a), -cos(a) * 0.35)
        var mid: Vector2 = dirv * 44.0 * sc
        var tip: Vector2 = dirv * 76.0 * sc + Vector2(0, 16.0 * sc)
        var col := frond if int(absf(a) * 10.0) % 2 == 0 else frond.lightened(0.12)
        Shapes.poly(self, [Vector2(-6, 0), mid + Vector2(-9, 2), tip, mid + Vector2(9, -2), Vector2(6, 0)], top, col)
    Shapes.circle(self, 7, top + Vector2(0, 5), Color(0.56, 0.4, 0.2))


func _reed_fence(x0: float, x1: float) -> void:
    var x := x0
    var rc := _c("reed", Color(0.84, 0.76, 0.46))
    while x < x1:
        var h := 42.0 + float(int(absf(x) * 13.0) % 18)
        var col := rc if int(absf(x)) % 3 != 0 else rc.darkened(0.14)
        Shapes.rect(self, Vector2(4, h), Vector2(x, GROUND_Y - h * 0.5), col)
        x += 9.0
    Shapes.rect(self, Vector2(x1 - x0, 4), Vector2((x0 + x1) * 0.5, GROUND_Y - 36), rc.darkened(0.3))
    Shapes.rect(self, Vector2(x1 - x0, 4), Vector2((x0 + x1) * 0.5, GROUND_Y - 18), rc.darkened(0.3))


func _mudbrick_house(x: float) -> void:
    var base := GROUND_Y
    var wall := _c("house", Color(0.82, 0.7, 0.52))
    Shapes.rect(self, Vector2(214, 190), Vector2(x, base - 95), wall)
    for r in range(6):
        Shapes.rect(self, Vector2(210, 2), Vector2(x, base - 24 - r * 30), wall.darkened(0.12))
    Shapes.rect(self, Vector2(234, 13), Vector2(x, base - 196), wall.darkened(0.2))
    for i in range(6):
        Shapes.rect(self, Vector2(7, 7), Vector2(x - 100 + i * 40, base - 204), Color(0.45, 0.33, 0.2))
    Shapes.rect(self, Vector2(42, 76), Vector2(x, base - 38), Color(0.36, 0.25, 0.15))
    Shapes.rect(self, Vector2(34, 30), Vector2(x - 68, base - 130), Color(0.3, 0.22, 0.14))
    Shapes.rect(self, Vector2(34, 30), Vector2(x + 68, base - 130), Color(0.3, 0.22, 0.14))
    Shapes.rect(self, Vector2(52, 90), Vector2(x + 132, base - 235), wall.darkened(0.08))
    Shapes.rect(self, Vector2(58, 9), Vector2(x + 132, base - 284), wall.darkened(0.2))
    Shapes.circle(self, 16, Vector2(x - 150, base - 16), Color(0.78, 0.44, 0.3))
    Shapes.rect(self, Vector2(26, 18), Vector2(x - 150, base - 30), Color(0.86, 0.56, 0.38))


func _haystack(x: float) -> void:
    var hc := _c("platform", Color(0.95, 0.8, 0.34))
    Shapes.poly(self, [Vector2(-36, 0), Vector2(-17, -48), Vector2(17, -48), Vector2(36, 0)], Vector2(x, GROUND_Y), hc)
    Shapes.poly(self, [Vector2(-19, 0), Vector2(-9, -42), Vector2(9, -42), Vector2(19, 0)], Vector2(x, GROUND_Y), hc.darkened(0.12))


func _cane_patch(x0: float, x1: float) -> void:
    var x := x0
    var cc := _c("cane", Color(0.3, 0.58, 0.24))
    while x < x1:
        var h := 96.0 + float(int(absf(x) * 7.0) % 44)
        Shapes.rect(self, Vector2(5, h), Vector2(x, GROUND_Y - h * 0.5 - 20), cc)
        Shapes.poly(self, [Vector2(0, 0), Vector2(16, -12), Vector2(18, -4)], Vector2(x + 2, GROUND_Y - h * 0.6), cc.lightened(0.1))
        Shapes.poly(self, [Vector2(0, 0), Vector2(-16, -14), Vector2(-18, -6)], Vector2(x - 2, GROUND_Y - h * 0.45), cc.darkened(0.08))
        x += 13.0


func _decor() -> void:
    var hill_a := _c("hill_a", Color(0.74, 0.87, 0.62))
    var hill_b := _c("hill_b", Color(0.68, 0.83, 0.56))
    var style := hills_style
    var x := -1200.0
    match style:
        "water":
            while x < 3600.0:
                Shapes.rect(self, Vector2(420, 54), Vector2(x, GROUND_Y - 14), hill_a)
                Shapes.rect(self, Vector2(420, 8), Vector2(x, GROUND_Y - 40), hill_b)
                var r := 0
                while r < 14:
                    var rx := x - 200.0 + r * 30.0
                    Shapes.rect(self, Vector2(4, 46 + float(r % 3) * 10), Vector2(rx, GROUND_Y - 46), hill_b.darkened(0.15))
                    r += 1
                x += 420.0
        "mound":
            while x < 3600.0:
                var m := Shapes.circle(self, 150, Vector2(x, GROUND_Y + 20), hill_a)
                m.scale = Vector2(1.9, 0.62)
                var m2 := Shapes.circle(self, 110, Vector2(x + 150, GROUND_Y + 34), hill_b)
                m2.scale = Vector2(1.7, 0.55)
                x += 330.0
        "treeline":
            while x < 3600.0:
                var t := Shapes.circle(self, 130, Vector2(x, GROUND_Y - 60), hill_a)
                t.scale = Vector2(0.9, 1.25)
                var t2 := Shapes.circle(self, 96, Vector2(x + 90, GROUND_Y - 40), hill_b)
                t2.scale = Vector2(0.85, 1.1)
                x += 190.0
        "dune":
            while x < 3600.0:
                Shapes.poly(self, [Vector2(-220, 0), Vector2(-40, -150), Vector2(150, -40), Vector2(220, 0)], Vector2(x, GROUND_Y), hill_a)
                Shapes.poly(self, [Vector2(-120, 0), Vector2(10, -104), Vector2(120, 0)], Vector2(x + 120, GROUND_Y), hill_b)
                x += 430.0
        _:
            while x < 3600.0:
                Shapes.circle(self, 120, Vector2(x, GROUND_Y - 20), hill_a)
                Shapes.circle(self, 96, Vector2(x + 60, GROUND_Y - 4), hill_b)
                x += 200.0
    if props.get("palms", true):
        x = -1150.0
        while x < 3450.0:
            _palm(x, 250.0 + float(int(absf(x) * 3.0) % 70), 1.25)
            x += 260.0
    if props.get("cane", true):
        x = -1150.0
        while x < 3450.0:
            _cane_patch(x, x + 120.0)
            x += 340.0
    if props.get("trees", true):
        var leaf := _c("tree", Color(0.3, 0.62, 0.28))
        x = -1150.0
        while x < 3450.0:
            Shapes.rect(self, Vector2(12, 120), Vector2(x, GROUND_Y - 84), Color(0.48, 0.33, 0.2))
            Shapes.circle(self, 62, Vector2(x, GROUND_Y - 168), leaf)
            Shapes.circle(self, 44, Vector2(x - 38, GROUND_Y - 142), leaf.lightened(0.1))
            Shapes.circle(self, 36, Vector2(x + 34, GROUND_Y - 134), leaf.darkened(0.08))
            x += 170.0
    if props.get("fence", true):
        _reed_fence(-1150.0, 3350.0)
    if props.get("crops", true):
        x = -1150.0
        while x < 3350.0:
            var tall := int(absf(x) / 120.0) % 2 == 0
            if tall:
                _cane_patch(x, x + 60.0)
            else:
                var i := 0
                while i < 5:
                    Shapes.rect(self, Vector2(3, 38), Vector2(x + i * 8, GROUND_Y - 19), Color(0.94, 0.8, 0.34))
                    Shapes.circle(self, 5, Vector2(x + i * 8, GROUND_Y - 42), Color(1.0, 0.88, 0.38))
                    i += 1
            x += 120.0
    if props.get("house", true):
        _mudbrick_house(-130.0)
    if props.get("haystacks", true):
        _haystack(430.0)
        _haystack(1150.0)
        _haystack(1880.0)


func _build_level() -> void:
    for s in level_data["segments"]:
        _ground(s[0], s[1])
    _decor()
    for p in level_data["platforms"]:
        _platform(p[0], p[1], p[2])
    # Water is drawn after the background decor so the cut, its walls and its banks
    # are never painted over by the field and horizon bands.
    for w in level_data["water"]:
        _water(w[0], w[1])
    for c in level_data["coins"]:
        _coin(c[0], c[1])
    for ins in level_data["insects"]:
        _spawn_insect(ins[0], ins[1], ins[2], ins[3], ins[4], ins[5])
    var cp: float = level_data["checkpoint_x"]
    Shapes.rect(self, Vector2(6, 60), Vector2(cp, GROUND_Y - 30), Color(0.5, 0.38, 0.24))
    Shapes.rect(self, Vector2(56, 30), Vector2(cp, GROUND_Y - 66), Color(0.75, 0.62, 0.4))
    var fx: float = level_data["flag_x"]
    Shapes.rect(self, Vector2(8, 120), Vector2(fx, GROUND_Y - 60), Color(0.9, 0.9, 0.9))
    Shapes.poly(self, [Vector2(0, 0), Vector2(60, 18), Vector2(0, 36)], Vector2(fx + 4, GROUND_Y - 120), Color(0.85, 0.2, 0.2))


func _spawn_insect(kind: String, x: float, lo: float, hi: float, spd: float, y: float) -> void:
    var ins := Insect2D.new()
    add_child(ins)
    ins.setup(kind, lo, hi, spd, Vector2(x, y))
    insects.append(ins)


func _spawn_hero() -> void:
    hero = Hero2D.new()
    hero.position = respawn_point
    add_child(hero)
    hero.apply_stats(GDData.character_by_id(Save.character))
    hero.died.connect(_on_hero_died)
    hero.jumped.connect(func() -> void:
        _play("jump")
        _say("jump"))
    hero.attacked.connect(func() -> void:
        _play("hoe")
        _say("attack"))


func _make_camera() -> void:
    cam = Camera2D.new()
    cam.position = Vector2(hero.position.x, GROUND_Y - 40)
    cam.zoom = Vector2(0.72, 0.72)
    cam.position_smoothing_enabled = true
    cam.position_smoothing_speed = 6.0
    var segs: Array = level_data["segments"]
    cam.limit_left = float(segs[0][0]) - 200.0
    cam.limit_right = float(segs[segs.size() - 1][1]) + 200.0
    cam.limit_top = -900
    cam.limit_bottom = 1400
    add_child(cam)
    cam.make_current()


func _make_ui() -> void:
    hud = Hud.new()
    add_child(hud)
    hud.setup(str(level_data["name"]))
    hud.set_hearts(hero.hearts, hero.max_hearts)
    hud.set_straw(Save.straw)
    hud.shop_pressed.connect(_open_shop)
    hud.retry_pressed.connect(func() -> void: get_tree().reload_current_scene())

    shop = ShopScreen.new()
    add_child(shop)
    shop.setup()
    shop.closed.connect(_on_shop_closed)

    home = Home.new()
    add_child(home)
    home.setup()
    home.play_pressed.connect(_start_level)
    home.characters_pressed.connect(_open_shop)
    home.levels_pressed.connect(_open_levels)

    level_select = LevelSelect.new()
    add_child(level_select)
    level_select.setup()
    level_select.level_chosen.connect(_choose_level)
    level_select.closed.connect(func() -> void: home.refresh())


func _show_home() -> void:
    playing = false
    hero.frozen = true
    hud.visible = false
    home.visible = true
    home.refresh()


func _start_level() -> void:
    home.visible = false
    hud.visible = true
    hero.frozen = false
    playing = true


func _open_levels() -> void:
    level_select.open_select()


func _choose_level(index: int) -> void:
    Save.level = clampi(index, 0, Levels.TOTAL - 1)
    Save.autostart = true
    Save.persist()
    get_tree().reload_current_scene()


func _open_shop() -> void:
    if hero != null:
        hero.frozen = true
    shop.open_shop()


func _on_shop_closed() -> void:
    if hero != null:
        hero.apply_stats(GDData.character_by_id(Save.character))
        hero.frozen = not playing
        hud.set_hearts(hero.hearts, hero.max_hearts)
    hud.set_straw(Save.straw)
    if home != null:
        home.refresh()


func _on_hero_died() -> void:
    hud.show_lose()


func _process(dt: float) -> void:
    if hero == null:
        return
    t += dt
    _follow(dt)
    if not playing:
        if capture:
            frame_i += 1
            if frame_i > 8:
                var shot := get_viewport().get_texture().get_image()
                shot.save_png("%s/f%04d.png" % [FRAME_DIR, frame_i - 8])
            if frame_i > 150:
                get_tree().quit()
        return
    _drive_input(dt)
    _check_insects()
    _check_coins(dt)
    _check_progress()
    if capture:
        frame_i += 1
        if frame_i > 8:
            var img := get_viewport().get_texture().get_image()
            img.save_png("%s/f%04d.png" % [FRAME_DIR, frame_i - 8])
        if frame_i > 260:
            get_tree().quit()


func _follow(dt: float) -> void:
    var target := Vector2(hero.position.x + 70.0, GROUND_Y - 40.0)
    if hero.position.y < GROUND_Y - 260.0:
        target.y = hero.position.y - 40.0
    cam.position = cam.position.lerp(target, clampf(dt * 5.0, 0.0, 1.0))
    if fg_layer != null:
        fg_layer.offset = Vector2(-cam.position.x * 0.14, 0.0)


func _drive_input(dt: float) -> void:
    if autoplay:
        hud.btn_right = true
        auto_jump -= dt
        auto_attack -= dt
        if auto_jump <= 0.0:
            hud.btn_jump = true
            auto_jump = 0.8
        else:
            hud.btn_jump = false
        if auto_attack <= 0.0:
            hud.btn_attack = true
            auto_attack = 1.2
        else:
            hud.btn_attack = false
    hero.in_left = hud.btn_left
    hero.in_right = hud.btn_right
    hero.in_jump = hud.btn_jump
    hero.in_attack = hud.btn_attack


func _check_insects() -> void:
    var hero_center := hero.position + Vector2(0, -31)
    for ins in insects:
        if not is_instance_valid(ins) or not ins.alive:
            continue
        var ic: Vector2 = ins.position + Vector2(0, ins.body_y)
        var d := hero_center - ic
        if absf(d.x) > 34.0:
            continue
        if absf(d.y) > 31.0 + ins.body_h:
            continue
        if hero.velocity.y > 60.0 and hero.position.y < ic.y + ins.body_h + 6.0:
            if ins.hit(2):
                straw_gained += 2
                hero.velocity.y = -520.0
                hud.flash("+2")
                _play("stomp")
                _say("stomp")
        elif hero.hurt():
            damage_taken += 1
            hud.set_hearts(hero.hearts, hero.max_hearts)
            _play("hurt")
            _say("hurt")

    if hero.is_swinging():
        for ins in insects:
            if not is_instance_valid(ins) or not ins.alive:
                continue
            var d2: Vector2 = ins.position - hero.position
            if absf(d2.y) > 90.0:
                continue
            if absf(d2.x) > hero.reach + 30.0:
                continue
            if signf(d2.x) != hero.facing and absf(d2.x) > 26.0:
                continue
            if ins.hit(1):
                straw_gained += 2
                hud.flash("+2")


func _check_coins(dt: float) -> void:
    for c in coins:
        if c == null or not is_instance_valid(c):
            continue
        if c.visible:
            c.rotation += dt * 3.0
            if hero.position.distance_to(c.position) < 48.0:
                c.visible = false
                straw_gained += 1
                hud.set_straw(Save.straw + straw_gained)
                hud.flash("+1")
                _play("straw")
                _say("straw")
                if straw_gained >= 20 and not milestone_done:
                    milestone_done = true
                    _say("milestone")


func _in_gap(x: float) -> bool:
    for w in level_data["water"]:
        if x > float(w[0]) and x < float(w[1]):
            return true
    return false


func _check_progress() -> void:
    if probe and _in_gap(hero.position.x):
        print("PROBE x=%.0f y=%.0f vy=%.0f floor=%s" % [hero.position.x, hero.position.y, hero.velocity.y, str(hero.is_on_floor())])
    var cp: float = level_data["checkpoint_x"]
    if hero.position.x > cp and respawn_point.x < cp - 50.0:
        respawn_point = Vector2(cp, GROUND_Y - 70.0)
        hud.flash("checkpoint")
    if hero.position.y > 760.0:
        if hero.hurt():
            hud.set_hearts(hero.hearts, hero.max_hearts)
        hero.reset_at(respawn_point)
    var fx: float = level_data["flag_x"]
    if not finished and hero.position.x > fx - 20.0:
        finished = true
        var collected := 0
        for c in coins:
            if c != null and is_instance_valid(c) and not c.visible:
                collected += 1
        var stars := 1
        if collected >= 14:
            stars += 1
        if damage_taken == 0:
            stars += 1
        var award := Levels.reward(level_index, collected, stars)
        Save.straw += award
        Save.best[str(level_index)] = stars
        if level_index + 1 < Levels.TOTAL:
            Save.level = level_index + 1
        Save.persist()
        hud.set_straw(Save.straw)
        hud.show_win(stars, award)
        _play("win")
        _say("win")
        hero.frozen = true
