extends WindowBase
## Menú de pausa: continuar, guardar, opciones, menú principal, salir.

func _init() -> void:
	super._init()
	pause_game = true

func build() -> void:
	title_label.text = tr("ui_paused")
	custom_minimum_size = Vector2(520, 460)
	body.add_child(button(tr("ui_resume"), func(): hud.close_window()))
	body.add_child(button(tr("ui_save"), func(): Game.save_game()))
	var opts := preload("res://scripts/ui/options_box.gd").new()
	body.add_child(opts)
	body.add_child(button(tr("ui_main_menu"), func():
		Game.save_game()
		get_tree().paused = false
		Events.request_travel.emit("__menu__")))
	body.add_child(button(tr("ui_quit"), func():
		Game.save_game()
		get_tree().quit()))
