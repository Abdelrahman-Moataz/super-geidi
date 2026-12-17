extends SceneTree

func _init() -> void:
    for i in [0, 1, 2, 3, 19, 20, 39, 40, 59, 60, 79, 80, 99]:
        var d := Levels.build(i)
        var coins: Array = d["coins"]
        var ins: Array = d["insects"]
        var plats: Array = d["platforms"]
        var gaps: Array = d["water"]
        var r_min := Levels.reward(i, int(coins.size() * 0.4), 1)
        var r_max := Levels.reward(i, coins.size(), 3)
        print("lvl %3d | %-22s | coins %2d | insects %2d | platforms %2d | gaps %d | flag %4d | straw %d-%d" % [i, str(d["name"]), coins.size(), ins.size(), plats.size(), gaps.size(), int(d["flag_x"]), r_min, r_max])
    quit()
