# سوبر جعيدي — Super Geidi

لعبة منصات أفقية بطابع صعيدي، مبنية بـ Godot 4. البطل فلاح بالجلابية البيضاء والعمامة والطاقية، بيحارب حشرات الحقل بالطورية، وبيجمع القش.

Side-scrolling platformer with an Upper Egyptian farmer hero. Godot 4, drawn entirely in code (vector shapes), no third-party art.

## التشغيل / Run

- Editor: افتح `project.godot` بـ Godot 4.8.
- Android: `godot --headless --export-release "Android" build/supergeidi2d.apk` (needs JDK 17 + Android SDK 36, see `STATUS.md`).
- Web: `godot --headless --export-release "Web" build/web/index.html`.
- APK: من صفحة الإصدارات / from the Releases page.

## المحتوى / What is in it

- 100 مرحلة في 5 أراضي: الحقل، الترعة، الجرن، النخل، الحد الصحراوي. كل أرض بلوحة ألوان وأفق مختلف.
- 6 شخصيات قابلة للشراء بالقش من محل البيت.
- حشرات: نمل، جراد، نحل، خنافس. القتل بالقفز على الرأس أو بالطورية.
- 3 قلوب، نقطة تفتيش، علم نهاية، نجوم على كل مرحلة.
- واجهة عربية، حفظ تلقائي للتقدم والقش.

## الكود / Code map

- `scripts/main2d.gd` — بناء المرحلة، الكاميرا، الأصوات، الصوت البشري.
- `scripts/lands.gd` — لوحات الألوان والأراضي الخمس.
- `scripts/levels.gd` — توليد المراحل المئة من بذرة ثابتة.
- `scripts/hero2d.gd`, `scripts/insect2d.gd` — البطل والحشرات.
- `scripts/level_select.gd` — شاشة المراحل.
- `scripts/shop.gd`, `scripts/home.gd` — المحل والشاشة الرئيسية.
- `scripts/save.gd` — الحفظ.

## الأصوات / Audio

المؤثرات في `assets/sfx/` أصلية ومصنوعة لهذا المشروع. مقاطع الصوت البشري في `assets/voice/` لها ملاحظة ترخيص منفصلة: `assets/voice/LICENCE-VOICE.md` — اقرأها قبل أي نشر عام.
