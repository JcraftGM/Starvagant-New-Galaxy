class_name GfxQuality
extends RefCounted
## Niveles de calidad gráfica (Opciones → Calidad gráfica). Lo que cambia entre niveles
## vive aquí; el resto del juego solo pregunta por level().

enum { LOW, MEDIUM, HIGH, ULTRA }

const LEVELS := [
	{"scale": 0.75, "msaa": Viewport.MSAA_DISABLED, "shadow": 2048, "soft": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, "ssao": false, "ssil": false, "volumetric": false, "particles": 0.5, "grass": 0.55},
	{"scale": 1.0, "msaa": Viewport.MSAA_DISABLED, "shadow": 4096, "soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "ssao": true, "ssil": false, "volumetric": false, "particles": 0.75, "grass": 0.8},
	{"scale": 1.0, "msaa": Viewport.MSAA_2X, "shadow": 4096, "soft": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, "ssao": true, "ssil": false, "volumetric": true, "particles": 1.0, "grass": 1.0},
	{"scale": 1.0, "msaa": Viewport.MSAA_4X, "shadow": 8192, "soft": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "ssao": true, "ssil": true, "volumetric": true, "particles": 1.5, "grass": 1.35},
]

static func level() -> int:
	return clampi(int(Loc.get_setting("video", "quality", HIGH)), LOW, ULTRA)

static func get_value(key: String) -> Variant:
	return LEVELS[level()][key]

## Aplica lo que depende de la ventana y del motor de dibujo.
static func apply(viewport: Viewport) -> void:
	var q: Dictionary = LEVELS[level()]
	viewport.msaa_3d = q.msaa
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if q.scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = q.scale
	RenderingServer.directional_shadow_atlas_set_size(q.shadow, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(q.soft)
