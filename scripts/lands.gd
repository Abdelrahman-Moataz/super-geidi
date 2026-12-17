class_name Lands

# Five lands, 20 levels each. A land owns the palette and which scenery props exist;
# a level owns only its layout (see levels.gd). Adding a land is a data entry here.
const LIST := [
    {
        "id": "field", "name": "الحقل", "levels": 20,
        "props": {"house": true, "palms": true, "cane": true, "trees": true, "fence": true, "haystacks": true, "crops": true, "hills": true}, "hills_style": "round",
        "pal": {
            "sky_top": Color(0.24, 0.52, 0.92), "sky_bottom": Color(1.0, 0.94, 0.72),
            "hill_a": Color(0.72, 0.88, 0.55), "hill_b": Color(0.6, 0.8, 0.45),
            "soil": Color(0.55, 0.37, 0.22), "soil_dark": Color(0.45, 0.29, 0.17),
            "grass": Color(0.48, 0.78, 0.28), "grass_dark": Color(0.36, 0.62, 0.2),
            "water": Color(0.14, 0.4, 0.6), "water_top": Color(0.6, 0.86, 0.94),
            "platform": Color(0.96, 0.78, 0.28), "tree": Color(0.28, 0.62, 0.26),
            "frond": Color(0.22, 0.56, 0.24), "cane": Color(0.3, 0.58, 0.24),
            "reed": Color(0.84, 0.76, 0.46), "house": Color(0.82, 0.7, 0.52),
        },
    },
    {
        "id": "canal", "name": "الترعة", "levels": 20,
        "props": {"house": false, "palms": true, "cane": true, "trees": true, "fence": true, "haystacks": false, "crops": true, "hills": true}, "hills_style": "water",
        "pal": {
            "sky_top": Color(0.16, 0.62, 0.78), "sky_bottom": Color(0.86, 0.97, 0.96),
            "hill_a": Color(0.5, 0.82, 0.72), "hill_b": Color(0.38, 0.72, 0.64),
            "soil": Color(0.38, 0.4, 0.3), "soil_dark": Color(0.3, 0.32, 0.24),
            "grass": Color(0.3, 0.72, 0.6), "grass_dark": Color(0.22, 0.58, 0.5),
            "water": Color(0.08, 0.5, 0.66), "water_top": Color(0.55, 0.92, 0.95),
            "platform": Color(0.9, 0.74, 0.34), "tree": Color(0.2, 0.56, 0.44),
            "frond": Color(0.16, 0.5, 0.4), "cane": Color(0.26, 0.56, 0.4),
            "reed": Color(0.78, 0.86, 0.5), "house": Color(0.7, 0.7, 0.56),
        },
    },
    {
        "id": "threshing", "name": "الجرن", "levels": 20,
        "props": {"house": true, "palms": false, "cane": false, "trees": true, "fence": true, "haystacks": true, "crops": true, "hills": true}, "hills_style": "mound",
        "pal": {
            "sky_top": Color(0.85, 0.6, 0.28), "sky_bottom": Color(1.0, 0.92, 0.68),
            "hill_a": Color(0.94, 0.8, 0.42), "hill_b": Color(0.86, 0.7, 0.34),
            "soil": Color(0.74, 0.56, 0.3), "soil_dark": Color(0.62, 0.45, 0.24),
            "grass": Color(0.92, 0.8, 0.4), "grass_dark": Color(0.8, 0.66, 0.3),
            "water": Color(0.2, 0.5, 0.6), "water_top": Color(0.66, 0.9, 0.9),
            "platform": Color(1.0, 0.84, 0.3), "tree": Color(0.62, 0.62, 0.28),
            "frond": Color(0.5, 0.54, 0.24), "cane": Color(0.62, 0.6, 0.26),
            "reed": Color(0.95, 0.85, 0.5), "house": Color(0.86, 0.72, 0.5),
        },
    },
    {
        "id": "grove", "name": "النخل", "levels": 20,
        "props": {"house": false, "palms": true, "cane": false, "trees": true, "fence": false, "haystacks": true, "crops": false, "hills": true}, "hills_style": "treeline",
        "pal": {
            "sky_top": Color(0.28, 0.62, 0.66), "sky_bottom": Color(0.88, 0.95, 0.82),
            "hill_a": Color(0.26, 0.58, 0.36), "hill_b": Color(0.2, 0.48, 0.3),
            "soil": Color(0.3, 0.34, 0.22), "soil_dark": Color(0.24, 0.26, 0.16),
            "grass": Color(0.24, 0.56, 0.28), "grass_dark": Color(0.16, 0.44, 0.22),
            "water": Color(0.1, 0.4, 0.42), "water_top": Color(0.5, 0.86, 0.82),
            "platform": Color(0.9, 0.74, 0.32), "tree": Color(0.14, 0.42, 0.22),
            "frond": Color(0.1, 0.38, 0.2), "cane": Color(0.2, 0.44, 0.22),
            "reed": Color(0.7, 0.78, 0.42), "house": Color(0.62, 0.6, 0.42),
        },
    },
    {
        "id": "desert", "name": "الحد الصحراوي", "levels": 20,
        "props": {"house": true, "palms": true, "cane": false, "trees": false, "fence": true, "haystacks": false, "crops": false, "hills": true}, "hills_style": "dune",
        "pal": {
            "sky_top": Color(0.9, 0.56, 0.32), "sky_bottom": Color(1.0, 0.9, 0.72),
            "hill_a": Color(0.96, 0.84, 0.58), "hill_b": Color(0.9, 0.76, 0.5),
            "soil": Color(0.88, 0.74, 0.5), "soil_dark": Color(0.78, 0.62, 0.4),
            "grass": Color(0.9, 0.84, 0.52), "grass_dark": Color(0.78, 0.72, 0.42),
            "water": Color(0.24, 0.6, 0.7), "water_top": Color(0.72, 0.94, 0.94),
            "platform": Color(1.0, 0.86, 0.4), "tree": Color(0.7, 0.66, 0.34),
            "frond": Color(0.6, 0.58, 0.28), "cane": Color(0.7, 0.66, 0.3),
            "reed": Color(0.96, 0.88, 0.6), "house": Color(0.9, 0.78, 0.56),
        },
    },
]


static func count() -> int:
    return LIST.size()


static func land(i: int) -> Dictionary:
    return LIST[clampi(i, 0, LIST.size() - 1)]


static func land_of_level(level_index: int) -> int:
    var per := int(LIST[0]["levels"])
    return clampi(int(level_index / per), 0, LIST.size() - 1)


static func level_in_land(level_index: int) -> int:
    var per := int(LIST[0]["levels"])
    return int(level_index % per) + 1
