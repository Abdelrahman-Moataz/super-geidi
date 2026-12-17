class_name LevelSelect
extends CanvasLayer

signal level_chosen(index: int)
signal closed

var font: Font
var root: Control
var straw_label: Label
var body: VBoxContainer


func _flat(c: Color, r := 12) -> StyleBoxFlat:
    var sb := StyleBoxFlat.new()
    sb.bg_color = c
    sb.corner_radius_top_left = r
    sb.corner_radius_top_right = r
    sb.corner_radius_bottom_left = r
    sb.corner_radius_bottom_right = r
    return sb


func setup() -> void:
    visible = false
    font = load("res://assets/fonts/Cairo.ttf")
    root = Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var th := Theme.new()
    th.default_font = font
    th.default_font_size = 24
    root.theme = th
    add_child(root)

    var bg := ColorRect.new()
    bg.color = Color(0.07, 0.06, 0.05, 1.0)
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.add_child(bg)

    var title := Label.new()
    title.text = "المراحل"
    title.position = Vector2(60, 34)
    title.add_theme_font_size_override("font_size", 44)
    root.add_child(title)

    straw_label = Label.new()
    straw_label.anchor_left = 1.0
    straw_label.anchor_right = 1.0
    straw_label.offset_left = -320.0
    straw_label.offset_right = -150.0
    straw_label.offset_top = 42.0
    straw_label.offset_bottom = 86.0
    straw_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    straw_label.add_theme_font_size_override("font_size", 30)
    root.add_child(straw_label)

    var close := Button.new()
    close.text = "قفل"
    close.focus_mode = Control.FOCUS_NONE
    close.add_theme_font_size_override("font_size", 24)
    close.anchor_left = 1.0
    close.anchor_right = 1.0
    close.offset_left = -130.0
    close.offset_right = -40.0
    close.offset_top = 36.0
    close.offset_bottom = 92.0
    close.pressed.connect(func() -> void: close_select())
    root.add_child(close)

    var scroll := ScrollContainer.new()
    scroll.position = Vector2(60, 116)
    scroll.size = Vector2(1160, 560)
    root.add_child(scroll)

    body = VBoxContainer.new()
    body.custom_minimum_size = Vector2(1130, 0)
    body.add_theme_constant_override("separation", 18)
    scroll.add_child(body)


func open_select() -> void:
    visible = true
    refresh()


func close_select() -> void:
    visible = false
    closed.emit()


func _state_box(fill: Color, border: Color, bw := 0) -> StyleBoxFlat:
    var sb := _flat(fill, 10)
    if bw > 0:
        sb.border_width_left = bw
        sb.border_width_right = bw
        sb.border_width_top = bw
        sb.border_width_bottom = bw
        sb.border_color = border
    return sb


func _legend_chip(text: String, fill: Color, border: Color, bw: int, txt: Color) -> Control:
    var b := Button.new()
    b.text = text
    b.focus_mode = Control.FOCUS_NONE
    b.custom_minimum_size = Vector2(150, 40)
    b.add_theme_font_size_override("font_size", 19)
    b.add_theme_stylebox_override("normal", _state_box(fill, border, bw))
    b.add_theme_stylebox_override("hover", _state_box(fill, border, bw))
    b.add_theme_stylebox_override("pressed", _state_box(fill, border, bw))
    b.add_theme_color_override("font_color", txt)
    b.add_theme_color_override("font_hover_color", txt)
    b.add_theme_color_override("font_pressed_color", txt)
    return b


func refresh() -> void:
    straw_label.text = "قش %d" % Save.straw
    for c in body.get_children():
        c.queue_free()

    # Furthest level the player may enter. Clamped to one past the highest cleared
    # level so a stray save value can never show a land as fully open at zero stars.
    var cleared_max := -1
    for k in Save.best.keys():
        var v := int(k)
        if int(Save.best[k]) > 0 and v > cleared_max:
            cleared_max = v
    var unlocked := clampi(mini(int(Save.level), cleared_max + 1), 0, Levels.TOTAL - 1)

    var legend := HBoxContainer.new()
    legend.add_theme_constant_override("separation", 12)
    var legend_l := Label.new()
    legend_l.text = "دليل الألوان"
    legend_l.add_theme_font_size_override("font_size", 20)
    legend_l.modulate = Color(1, 1, 1, 0.65)
    legend.add_child(legend_l)
    legend.add_child(_legend_chip("خلصتها ★", Color(0.85, 0.66, 0.16), Color(0, 0, 0, 0), 0, Color(0.18, 0.12, 0.02)))
    legend.add_child(_legend_chip("مفتوحة", Color(0.12, 0.26, 0.15), Color(0.55, 0.92, 0.5), 3, Color(1, 1, 1)))
    legend.add_child(_legend_chip("مقفولة", Color(0.09, 0.09, 0.08), Color(0, 0, 0, 0), 0, Color(0.55, 0.55, 0.5, 0.7)))
    body.add_child(legend)

    for li in range(Lands.count()):
        var land := Lands.land(li)
        var done := 0
        for i in range(20):
            if int(Save.best.get(str(li * 20 + i), 0)) > 0:
                done += 1
        var first_idx := li * 20
        var land_open := first_idx <= unlocked
        var land_done := done == 20

        var head := HBoxContainer.new()
        head.add_theme_constant_override("separation", 16)
        var name_l := Label.new()
        name_l.text = str(land["name"])
        name_l.add_theme_font_size_override("font_size", 30)
        if not land_open:
            name_l.modulate = Color(1, 1, 1, 0.45)
        head.add_child(name_l)
        var badge := Button.new()
        badge.focus_mode = Control.FOCUS_NONE
        badge.disabled = true
        badge.add_theme_font_size_override("font_size", 18)
        if not land_open:
            badge.text = "مقفولة"
            badge.add_theme_stylebox_override("disabled", _flat(Color(0.09, 0.09, 0.08), 8))
            badge.add_theme_color_override("font_disabled_color", Color(0.6, 0.6, 0.55, 0.8))
        elif land_done:
            badge.text = "خلصتها"
            badge.add_theme_stylebox_override("disabled", _flat(Color(0.85, 0.66, 0.16), 8))
            badge.add_theme_color_override("font_disabled_color", Color(0.18, 0.12, 0.02))
        else:
            badge.text = "مفتوحة"
            badge.add_theme_stylebox_override("disabled", _state_box(Color(0.12, 0.26, 0.15), Color(0.55, 0.92, 0.5), 3))
            badge.add_theme_color_override("font_disabled_color", Color(1, 1, 1))
        head.add_child(badge)
        var count_l := Label.new()
        count_l.text = "خلصت %d من 20" % done
        count_l.add_theme_font_size_override("font_size", 22)
        count_l.modulate = Color(1, 1, 1, 0.8)
        head.add_child(count_l)
        body.add_child(head)

        var grid := GridContainer.new()
        grid.columns = 10
        grid.add_theme_constant_override("h_separation", 8)
        grid.add_theme_constant_override("v_separation", 8)
        for i in range(20):
            var idx := li * 20 + i
            var stars := int(Save.best.get(str(idx), 0))
            var b := Button.new()
            b.focus_mode = Control.FOCUS_NONE
            b.custom_minimum_size = Vector2(64, 58)
            b.add_theme_font_size_override("font_size", 20)
            b.text = str(i + 1)
            var captured := idx
            if stars > 0:
                b.add_theme_stylebox_override("normal", _flat(Color(0.85, 0.66, 0.16), 10))
                b.add_theme_stylebox_override("hover", _flat(Color(0.92, 0.74, 0.22), 10))
                b.add_theme_stylebox_override("pressed", _flat(Color(0.7, 0.54, 0.12), 10))
                b.add_theme_color_override("font_color", Color(0.18, 0.12, 0.02))
                var sl := Label.new()
                sl.text = "★".repeat(stars)
                sl.add_theme_font_size_override("font_size", 14)
                sl.add_theme_color_override("font_color", Color(0.35, 0.2, 0.0))
                sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
                sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
                sl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
                sl.offset_top = -19.0
                sl.offset_bottom = -1.0
                b.add_child(sl)
                b.pressed.connect(func() -> void: level_chosen.emit(captured))
            elif idx <= unlocked:
                b.add_theme_stylebox_override("normal", _state_box(Color(0.12, 0.26, 0.15), Color(0.55, 0.92, 0.5), 3))
                b.add_theme_stylebox_override("hover", _state_box(Color(0.16, 0.34, 0.2), Color(0.65, 1.0, 0.6), 3))
                b.add_theme_stylebox_override("pressed", _state_box(Color(0.1, 0.22, 0.13), Color(0.55, 0.92, 0.5), 3))
                b.add_theme_color_override("font_color", Color(1, 1, 1))
                b.pressed.connect(func() -> void: level_chosen.emit(captured))
            else:
                b.disabled = true
                b.add_theme_stylebox_override("disabled", _flat(Color(0.09, 0.09, 0.08), 10))
                b.add_theme_color_override("font_disabled_color", Color(0.5, 0.5, 0.46, 0.6))
            grid.add_child(b)
        body.add_child(grid)
