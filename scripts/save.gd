extends Node

const PATH := "user://save.cfg"

var straw := 0
var owned: Array = ["geidi"]
var character := "geidi"
var best: Dictionary = {}
var level := 0
var autostart := false


func load_save() -> void:
    var cf := ConfigFile.new()
    if cf.load(PATH) == OK:
        straw = int(cf.get_value("game", "straw", 0))
        owned = cf.get_value("game", "owned", ["geidi"])
        character = str(cf.get_value("game", "character", "geidi"))
        best = cf.get_value("game", "best", {})
        level = int(cf.get_value("game", "level", 0))


func persist() -> void:
    var cf := ConfigFile.new()
    cf.set_value("game", "straw", straw)
    cf.set_value("game", "owned", owned)
    cf.set_value("game", "character", character)
    cf.set_value("game", "best", best)
    cf.set_value("game", "level", level)
    cf.save(PATH)
