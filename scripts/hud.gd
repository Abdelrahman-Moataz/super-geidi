class_name Hud
extends CanvasLayer

signal shop_pressed
signal retry_pressed

var btn_left := false
var btn_right := false
var btn_jump := false
var btn_attack := false

var font: Font
var root: Control
var hearts_row: HBoxContainer
var straw_label: Label
var level_label: Label
var flash_label: Label
var card: PanelContainer
var card_title: Label
var card_sub: Label
var card_buttons: HBoxContainer
var heart_nodes: Array = []
var flash_t := 0.0


func _flat(c: Color, radius := 10) -> StyleBoxFlat:
    var sb := StyleBoxFlat.new()
    sb.bg_color = c
    sb.corner_radius_top_left = radius
    sb.corner_radius_top_right = radius
    sb.corner_radius_bottom_left = radius
    sb.corner_radius_bottom_right = radius
    return sb


func _btn(parent: Control, text: String, rect: Rect2, size: int) -> Button:
    var b := Button.new()
    b.text = text
    b.focus_mode = Control.FOCUS_NONE
    b.add_theme_font_size_override("font_size", size)
    b.add_theme_stylebox_override("normal", _flat(Color(0.16, 0.14, 0.11, 0.86), 14))
    b.add_theme_stylebox_override("hover", _flat(Color(0.22, 0.2, 0.16, 0.92), 14))
    b.add_theme_stylebox_override("pressed", _flat(Color(0.3, 0.42, 0.2, 0.95), 14))
    b.position = rect.position
    b.size = rect.size
    parent.add_child(b)
    return b


func _hold_btn(parent: Control, text: String, rect: Rect2) -> Button:
    var b := _btn(parent, text, rect, 34)
    b.button_down.connect(func() -> void:
        if text == "<":
            btn_left = true
        elif text == ">":
            btn_right = true
        elif text == "اقفز":
            btn_jump = true
        else:
            btn_attack = true)
    b.button_up.connect(func() -> void:
        if text == "<":
            btn_left = false
        elif text == ">":
            btn_right = false
        elif text == "اقفز":
            btn_jump = false
        else:
            btn_attack = false)
    return b


func setup(level_name: String) -> void:
    font = load("res://assets/fonts/Cairo.ttf")
    root = Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.mouse_filter = Control.MOUSE_FILTER_PASS
    var th := Theme.new()
    th.default_font = font
    th.default_font_size = 26
    root.theme = th
    add_child(root)

    hearts_row = HBoxContainer.new()
    hearts_row.position = Vector2(30, 22)
    hearts_row.add_theme_constant_override("separation", 8)
    root.add_child(hearts_row)

    straw_label = Label.new()
    straw_label.position = Vector2(900, 18)
    straw_label.size = Vector2(200, 44)
    straw_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    straw_label.add_theme_font_size_override("font_size", 30)
    root.add_child(straw_label)

    var sb := _btn(root, "المحل", Rect2(1120, 16, 130, 50), 24)
    sb.pressed.connect(func() -> void: shop_pressed.emit())

    level_label = Label.new()
    level_label.position = Vector2(440, 16)
    level_label.size = Vector2(400, 44)
    level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    level_label.add_theme_font_size_override("font_size", 32)
    level_label.text = level_name
    root.add_child(level_label)

    flash_label = Label.new()
    flash_label.position = Vector2(540, 90)
    flash_label.size = Vector2(200, 40)
    flash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    flash_label.add_theme_font_size_override("font_size", 30)
    flash_label.modulate = Color(1, 1, 1, 0)
    root.add_child(flash_label)

    _hold_btn(root, "<", Rect2(40, 556, 110, 130))
    _hold_btn(root, ">", Rect2(170, 556, 110, 130))
    _hold_btn(root, "شومة", Rect2(950, 556, 140, 130))
    _hold_btn(root, "اقفز", Rect2(1110, 556, 130, 130))

    card = PanelContainer.new()
    var csb := _flat(Color(0.1, 0.09, 0.07, 0.95), 20)
    csb.content_margin_left = 40
    csb.content_margin_right = 40
    csb.content_margin_top = 28
    csb.content_margin_bottom = 28
    card.add_theme_stylebox_override("panel", csb)
    card.visible = false
    var center := CenterContainer.new()
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    center.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(center)
    center.add_child(card)

    var vb := VBoxContainer.new()
    vb.add_theme_constant_override("separation", 16)
    card.add_child(vb)

    card_title = Label.new()
    card_title.add_theme_font_size_override("font_size", 46)
    card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    vb.add_child(card_title)

    card_sub = Label.new()
    card_sub.add_theme_font_size_override("font_size", 28)
    card_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    vb.add_child(card_sub)

    card_buttons = HBoxContainer.new()
    card_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
    card_buttons.add_theme_constant_override("separation", 18)
    vb.add_child(card_buttons)


func set_hearts(current: int, maximum: int) -> void:
    while heart_nodes.size() < maximum:
        var p := Panel.new()
        p.custom_minimum_size = Vector2(34, 30)
        p.add_theme_stylebox_override("panel", _flat(Color(0.85, 0.25, 0.25), 8))
        hearts_row.add_child(p)
        heart_nodes.append(p)
    for i in range(heart_nodes.size()):
        var p: Panel = heart_nodes[i]
        if i < current:
            p.add_theme_stylebox_override("panel", _flat(Color(0.85, 0.25, 0.25), 8))
            p.modulate = Color(1, 1, 1, 1)
        else:
            p.add_theme_stylebox_override("panel", _flat(Color(0.25, 0.22, 0.2), 8))
            p.modulate = Color(1, 1, 1, 0.7)


func set_straw(total: int) -> void:
    straw_label.text = "قش %d" % total


func flash(text: String) -> void:
    flash_label.text = text
    flash_t = 0.7


func show_win(stars: int, straw_earned: int) -> void:
    card_title.text = "خلصت الحقل!"
    card_sub.text = "نجوم %d من 3   |   قش +%d" % [stars, straw_earned]
    _clear_buttons()
    var again := _btn(card_buttons, "تاني", Rect2(Vector2.ZERO, Vector2(150, 60)), 28)
    again.custom_minimum_size = Vector2(150, 60)
    again.pressed.connect(func() -> void: retry_pressed.emit())
    card.visible = true


func show_lose() -> void:
    card_title.text = "خسرت"
    card_sub.text = "الحشرات غلبتك المرة دي"
    _clear_buttons()
    var again := _btn(card_buttons, "تاني", Rect2(Vector2.ZERO, Vector2(150, 60)), 28)
    again.custom_minimum_size = Vector2(150, 60)
    again.pressed.connect(func() -> void: retry_pressed.emit())
    card.visible = true


func _clear_buttons() -> void:
    for c in card_buttons.get_children():
        c.queue_free()


func _process(dt: float) -> void:
    if flash_t > 0.0:
        flash_t -= dt
        flash_label.modulate = Color(1, 1, 1, clampf(flash_t / 0.7, 0.0, 1.0))
    else:
        flash_label.modulate = Color(1, 1, 1, 0)
