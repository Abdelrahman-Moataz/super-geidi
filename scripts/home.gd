class_name Home
extends CanvasLayer

signal play_pressed
signal characters_pressed
signal levels_pressed

var font: Font
var root: Control
var straw_label: Label
var equipped_label: Label
var sub_level: Label


func _flat(c: Color, r := 16) -> StyleBoxFlat:
    var sb := StyleBoxFlat.new()
    sb.bg_color = c
    sb.corner_radius_top_left = r
    sb.corner_radius_top_right = r
    sb.corner_radius_bottom_left = r
    sb.corner_radius_bottom_right = r
    sb.content_margin_left = 18
    sb.content_margin_right = 18
    sb.content_margin_top = 10
    sb.content_margin_bottom = 10
    return sb


func _button(parent: Control, text: String, pos: Vector2, size: Vector2, fs: int) -> Button:
    var b := Button.new()
    b.text = text
    b.focus_mode = Control.FOCUS_NONE
    b.add_theme_font_size_override("font_size", fs)
    b.add_theme_stylebox_override("normal", _flat(Color(0.16, 0.14, 0.11, 0.92)))
    b.add_theme_stylebox_override("hover", _flat(Color(0.22, 0.2, 0.16, 0.95)))
    b.add_theme_stylebox_override("pressed", _flat(Color(0.32, 0.45, 0.22, 0.98)))
    b.position = pos
    b.size = size
    parent.add_child(b)
    return b


func setup() -> void:
    font = load("res://assets/fonts/Cairo.ttf")
    root = Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var th := Theme.new()
    th.default_font = font
    th.default_font_size = 26
    root.theme = th
    add_child(root)

    var shade := ColorRect.new()
    shade.color = Color(0.06, 0.05, 0.04, 0.52)
    shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.add_child(shade)

    var plate := PanelContainer.new()
    plate.add_theme_stylebox_override("panel", _flat(Color(0.06, 0.05, 0.04, 0.55), 30))
    plate.position = Vector2(290, 60)
    plate.size = Vector2(700, 250)
    root.add_child(plate)

    var title := Label.new()
    title.text = "سوبر جعيدي"
    title.add_theme_font_size_override("font_size", 80)
    title.position = Vector2(0, 52)
    title.size = Vector2(1280, 158)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    root.add_child(title)

    var sub := Label.new()
    sub.text = "جعيدي في المزرعة"
    sub.add_theme_font_size_override("font_size", 32)
    sub.position = Vector2(0, 208)
    sub.size = Vector2(1280, 50)
    sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    sub.modulate = Color(1, 1, 1, 0.85)
    root.add_child(sub)

    var pill := PanelContainer.new()
    pill.add_theme_stylebox_override("panel", _flat(Color(0.12, 0.11, 0.08, 0.9), 22))
    pill.anchor_left = 1.0
    pill.anchor_right = 1.0
    pill.offset_left = -270.0
    pill.offset_right = -30.0
    pill.offset_top = 28.0
    pill.offset_bottom = 92.0
    root.add_child(pill)
    straw_label = Label.new()
    straw_label.add_theme_font_size_override("font_size", 34)
    straw_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    pill.add_child(straw_label)

    var play := _button(root, "العب", Vector2(490, 320), Vector2(300, 96), 44)
    play.pressed.connect(func() -> void: play_pressed.emit())

    var chars := _button(root, "الشخصيات والمحل", Vector2(360, 440), Vector2(280, 76), 30)
    chars.pressed.connect(func() -> void: characters_pressed.emit())

    var levels := _button(root, "المراحل", Vector2(660, 440), Vector2(260, 76), 30)
    levels.pressed.connect(func() -> void: levels_pressed.emit())

    equipped_label = Label.new()
    equipped_label.add_theme_font_size_override("font_size", 26)
    equipped_label.position = Vector2(0, 536)
    equipped_label.size = Vector2(1280, 40)
    equipped_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    equipped_label.modulate = Color(1, 1, 1, 0.8)
    root.add_child(equipped_label)

    sub_level = Label.new()
    sub_level.add_theme_font_size_override("font_size", 26)
    sub_level.position = Vector2(0, 264)
    sub_level.size = Vector2(1280, 40)
    sub_level.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    sub_level.modulate = Color(1, 1, 1, 0.9)
    root.add_child(sub_level)

    var hint := Label.new()
    hint.text = "اقفز، اضرب الحشرات بالشومة، ولم القش"
    hint.add_theme_font_size_override("font_size", 24)
    hint.position = Vector2(0, 648)
    hint.size = Vector2(1280, 40)
    hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    hint.modulate = Color(1, 1, 1, 0.65)
    root.add_child(hint)


func refresh() -> void:
    straw_label.text = "قش %d" % Save.straw
    var ch := GDData.character_by_id(Save.character)
    equipped_label.text = "لابس: %s" % str(ch["name"])
    var li := clampi(int(Save.level), 0, Levels.TOTAL - 1)
    var d := Levels.build(li)
    sub_level.text = str(d["name"])
