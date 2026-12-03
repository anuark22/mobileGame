extends Node
## Persistent user settings autoload (volumes, mute flags, FPS mode, debug unlocks).

signal settings_changed

const SETTINGS_PATH: String = "user://settings.cfg"

var master_volume: float = 0.85
var music_volume: float = 0.55
var sfx_volume: float = 0.85
var music_muted: bool = false
var sfx_muted: bool = false
var target_fps: int = 0 # 0 = Auto (VSync), 60 = 60 FPS, 120 = 120 FPS
var show_fps: bool = true
var unlock_all_levels: bool = false


func _ready() -> void:
	load_settings()
	apply_all()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	master_volume = float(cfg.get_value("audio", "master_volume", 0.85))
	music_volume = float(cfg.get_value("audio", "music_volume", 0.55))
	sfx_volume = float(cfg.get_value("audio", "sfx_volume", 0.85))
	music_muted = bool(cfg.get_value("audio", "music_muted", false))
	sfx_muted = bool(cfg.get_value("audio", "sfx_muted", false))
	target_fps = int(cfg.get_value("performance", "target_fps", 0))
	show_fps = bool(cfg.get_value("performance", "show_fps", true))
	unlock_all_levels = bool(cfg.get_value("gameplay", "unlock_all_levels", false))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "music_muted", music_muted)
	cfg.set_value("audio", "sfx_muted", sfx_muted)
	cfg.set_value("performance", "target_fps", target_fps)
	cfg.set_value("performance", "show_fps", show_fps)
	cfg.set_value("gameplay", "unlock_all_levels", unlock_all_levels)
	cfg.save(SETTINGS_PATH)


func apply_all() -> void:
	AudioManager.apply_volumes(master_volume, music_volume, sfx_volume, music_muted, sfx_muted)
	if DisplayServer.get_name() != "headless":
		if target_fps <= 0:
			Engine.max_fps = 0
			if not OS.has_feature("mobile"):
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		else:
			if not OS.has_feature("mobile"):
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			Engine.max_fps = target_fps
	settings_changed.emit()


func set_master_volume(val: float) -> void:
	master_volume = clampf(val, 0.0, 1.0)
	apply_all()
	save_settings()


func set_music_volume(val: float) -> void:
	music_volume = clampf(val, 0.0, 1.0)
	apply_all()
	save_settings()


func set_sfx_volume(val: float) -> void:
	sfx_volume = clampf(val, 0.0, 1.0)
	apply_all()
	save_settings()


func set_music_muted(muted: bool) -> void:
	music_muted = muted
	apply_all()
	save_settings()


func set_sfx_muted(muted: bool) -> void:
	sfx_muted = muted
	apply_all()
	save_settings()


func set_target_fps(fps_mode: int) -> void:
	target_fps = fps_mode
	apply_all()
	save_settings()


func set_show_fps(visible_flag: bool) -> void:
	show_fps = visible_flag
	apply_all()
	save_settings()


func set_unlock_all_levels(enabled: bool) -> void:
	unlock_all_levels = enabled
	apply_all()
	save_settings()
	ProgressManager.progress_changed.emit()
