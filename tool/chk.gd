extends SceneTree
func _init() -> void:
    for li in [0, 20]:
        var d := Levels.build(li)
        print("lvl ", li, " water=", d["water"])
        print("   checkpoint=", d["checkpoint_x"], " flag=", d["flag_x"])
        print("   segs=", d["segments"])
    quit()
