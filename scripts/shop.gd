class_name ShopScreen
extends CanvasLayer

signal closed

var font: Font
var root: Control
var straw_label: Label
var rows: VBoxContainer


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
    bg.color = Color(0.07, 0.06, 0.05, 0.96)
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.add_child(bg)

    var title := Label.new()
    title.text = "محل جعيدي"
    title.position = Vector2(60, 40)
    title.add_theme_font_size_override("font_size", 44)
    root.add_child(title)

    straw_label = Label.new()
    straw_label.position = Vector2(880, 48)
    straw_label.size = Vector2(200, 44)
    straw_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    straw_label.add_theme_font_size_override("font_size", 32)
    root.add_child(straw_label)

    var close := Button.new()
    close.text = "قفل"
    close.position = Vector2(1120, 40)
    close.size = Vector2(120, 54)
    close.focus_mode = Control.FOCUS_NONE
    close.add_theme_font_size_override("font_size", 26)
    close.pressed.connect(func() -> void: close_shop())
    root.add_child(close)

    var scroll := ScrollContainer.new()
    scroll.position = Vector2(60, 130)
    scroll.size = Vector2(1180, 520)
    root.add_child(scroll)

    rows = VBoxContainer.new()
    rows.custom_minimum_size = Vector2(1150, 0)
    rows.add_theme_constant_override("separation", 12)
    scroll.add_child(rows)


func open_shop() -> void:
    visible = true
    refresh()


func close_shop() -> void:
    visible = false
    closed.emit()


func refresh() -> void:
    straw_label.text = "قش %d" % Save.straw
    for c in rows.get_children():
        c.queue_free()
    for ch in GDData.CHARACTERS:
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 18)
        row.custom_minimum_size = Vector2(1140, 74)

        var name_l := Label.new()
        name_l.text = str(ch["name"])
        name_l.custom_minimum_size = Vector2(220, 0)
        name_l.add_theme_font_size_override("font_size", 30)
        row.add_child(name_l)

        var desc_l := Label.new()
        desc_l.text = str(ch["desc"])
        desc_l.custom_minimum_size = Vector2(330, 0)
        desc_l.add_theme_font_size_override("font_size", 22)
        desc_l.modulate = Color(1, 1, 1, 0.75)
        row.add_child(desc_l)

        var price_l := Label.new()
        price_l.text = ("مجاني" if int(ch["price"]) == 0 else "قش %d" % int(ch["price"]))
        price_l.custom_minimum_size = Vector2(160, 0)
        price_l.add_theme_font_size_override("font_size", 24)
        row.add_child(price_l)

        var action := Button.new()
        action.focus_mode = Control.FOCUS_NONE
        action.custom_minimum_size = Vector2(180, 60)
        action.add_theme_font_size_override("font_size", 24)
        var cid := str(ch["id"])
        if Save.character == cid:
            action.text = "لابسها"
            action.disabled = true
        elif Save.owned.has(cid):
            action.text = "البسها"
            action.pressed.connect(func() -> void:
                Save.character = cid
                Save.persist()
                refresh())
        else:
            action.text = "اشتري"
            action.disabled = Save.straw < int(ch["price"])
            action.pressed.connect(func() -> void:
                if Save.straw >= int(ch["price"]):
                    Save.straw -= int(ch["price"])
                    Save.owned.append(cid)
                    Save.character = cid
                    Save.persist()
                    refresh())
        row.add_child(action)
        rows.add_child(row)
