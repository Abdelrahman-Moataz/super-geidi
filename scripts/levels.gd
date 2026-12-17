class_name Levels

const GROUND_Y := 560.0
const TOTAL := 100


static func build(level_index: int) -> Dictionary:
    var land_i := Lands.land_of_level(level_index)
    var in_land := Lands.level_in_land(level_index) - 1
    var rng := RandomNumberGenerator.new()
    rng.seed = 7919 * (land_i + 1) + 31 * (in_land + 1) + 17
    var diff := 1.0 + 0.28 * float(land_i) + 0.02 * float(in_land)
    var gap_w := 96.0 + 14.0 * float(land_i)
    var gap_count := 3 + land_i + int(in_land / 5)
    var seg_min := 320.0 - 6.0 * float(land_i)

    var segments: Array = [[-1150.0, 300.0]]
    var water: Array = []
    var cursor := 300.0
    for i in range(gap_count):
        var g0 := cursor
        var g1 := cursor + gap_w
        water.append([g0, g1])
        var seg_len: float = maxf(seg_min, 300.0 + rng.randf_range(-40.0, 150.0))
        segments.append([g1, g1 + seg_len])
        cursor = g1 + seg_len
    var last_end := cursor + 560.0 + 40.0 * float(land_i)
    segments.append([cursor, last_end])
    var flag_x := last_end - 140.0

    var platforms: Array = []
    var coin_rows: Array = []
    for s in segments:
        var x0: float = s[0]
        var x1: float = s[1]
        if x1 < 0.0:
            continue
        var px := x0 + 150.0
        while px < x1 - 120.0:
            if rng.randf() < 0.45:
                platforms.append([px, GROUND_Y - rng.randf_range(110.0, 160.0), 140.0])
                coin_rows.append([px, GROUND_Y - 210.0])
            px += rng.randf_range(220.0, 340.0)
    var coins: Array = []
    for s in segments:
        var x0: float = s[0]
        var x1: float = s[1]
        var cx: float = maxf(x0 + 40.0, -180.0)
        while cx < x1 - 30.0:
            coins.append([cx, GROUND_Y - 70.0])
            cx += 100.0
    for c in coin_rows:
        coins.append([c[0], c[1]])

    var kinds_by_land := [
        ["ant", "hopper"],
        ["ant", "hopper", "bee"],
        ["ant", "hopper", "beetle"],
        ["hopper", "bee", "beetle"],
        ["ant", "hopper", "bee", "beetle"],
    ]
    var kinds: Array = kinds_by_land[clampi(land_i, 0, 4)]
    var insects: Array = []
    var count := 3 + land_i + int(in_land / 4)
    for s in segments:
        var x0: float = s[0]
        var x1: float = s[1]
        if x1 < 0.0:
            continue
        var place := x0 + 120.0
        while place < x1 - 80.0 and insects.size() < count:
            var kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
            var lo := maxf(x0 + 30.0, 0.0)
            var hi := x1 - 30.0
            if hi - lo > 120.0:
                var y := GROUND_Y - 140.0 if kind == "bee" else GROUND_Y
                insects.append([kind, place, lo, hi, 60.0 + 12.0 * diff + rng.randf_range(-8.0, 14.0), y])
            place += 380.0
    return {
        "index": level_index,
        "land": land_i,
        "in_land": in_land + 1,
        "name": "%s — مرحلة %d" % [str(Lands.land(land_i)["name"]), in_land + 1],
        "segments": segments,
        "water": water,
        "platforms": platforms,
        "coins": coins,
        "insects": insects,
        "flag_x": flag_x,
        "checkpoint_x": float(segments[1 + int(segments.size() / 2)][0]) + 40.0,
        "difficulty": diff,
    }


# Straw economy. Base for finishing, plus what you collected, plus stars,
# plus a per-land bonus so later lands pay better than early ones.
static func reward(level_index: int, collected: int, stars: int) -> int:
    var land_i := Lands.land_of_level(level_index)
    var base := 40 + 10 * land_i
    return base + collected + 10 * stars
