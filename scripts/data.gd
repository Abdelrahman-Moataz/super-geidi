class_name GDData

const CHARACTERS := [
    {"id": "geidi", "name": "جعيدي", "price": 0, "speed": 7.0, "jump": 9.6, "hearts": 3, "reach": 1.5, "body": Color(0.95, 0.95, 0.9), "desc": "الفلاح الأصلي"},
    {"id": "moallem", "name": "المعلم", "price": 250, "speed": 7.4, "jump": 9.6, "hearts": 3, "reach": 1.5, "body": Color(0.55, 0.62, 0.78), "desc": "أسرع شوية"},
    {"id": "omda", "name": "العمدة", "price": 500, "speed": 6.6, "jump": 9.6, "hearts": 4, "reach": 1.5, "body": Color(0.85, 0.8, 0.62), "desc": "قلب زيادة"},
    {"id": "shab", "name": "الشب الصعيدي", "price": 750, "speed": 7.0, "jump": 10.8, "hearts": 3, "reach": 1.5, "body": Color(0.62, 0.78, 0.6), "desc": "نطة أعلى"},
    {"id": "sheikh", "name": "الشيخ", "price": 1000, "speed": 6.8, "jump": 9.6, "hearts": 3, "reach": 2.1, "body": Color(0.98, 0.98, 0.98), "desc": "شومة أطول"},
    {"id": "walad", "name": "الولد", "price": 1300, "speed": 7.6, "jump": 11.4, "hearts": 2, "reach": 1.4, "body": Color(0.9, 0.6, 0.45), "desc": "سريع ونطة عالية بس قلبه ضعيف"},
]


static func character_by_id(id: String) -> Dictionary:
    for c in CHARACTERS:
        if c["id"] == id:
            return c
    return CHARACTERS[0]
