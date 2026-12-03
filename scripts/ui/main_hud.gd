extends CanvasLayer
## Heads-Up Display showing level metadata, score progress, moves left, combos, and end modal.

signal restart_requested

@onready var level_label: Label = $MarginContainer/VBoxContainer/TopBar/Margin/HBox/LevelBox/LevelLabel
@onready var score_label: Label = $MarginContainer/VBoxContainer/TopBar/Margin/HBox/ScoreBox/ScoreLabel
@onready var moves_label: Label = $MarginContainer/VBoxContainer/TopBar/Margin/HBox/MovesBox/MovesLabel
@onready var combo_label: Label = $MarginContainer/VBoxContainer/ComboLabel
@onready var reset_button: Button = $MarginContainer/VBoxContainer/TopBar/Margin/HBox/ResetButton
@onready var end_overlay: Control = $EndOverlay
@onready var end_title_label: Label = $EndOverlay/CenterContainer/Panel/Margin/VBox/EndTitleLabel
@onready var end_score_label: Label = $EndOverlay/CenterContainer/Panel/Margin/VBox/EndScoreLabel
@onready var restart_button: Button = $EndOverlay/CenterContainer/Panel/Margin/VBox/RestartButton


func _ready() -> void:
	GameState.level_started.connect(_on_level_started)
	GameState.score_changed.connect(_on_score_changed)
	GameState.moves_changed.connect(_on_moves_changed)
	GameState.combo_changed.connect(_on_combo_changed)
	GameState.level_won.connect(_on_level_won)
	GameState.level_lost.connect(_on_level_lost)

	reset_button.pressed.connect(_on_restart_pressed)
	restart_button.pressed.connect(_on_restart_pressed)

	end_overlay.visible = false
	combo_label.visible = false


func _on_level_started(level_id: int, level_name: String) -> void:
	level_label.text = "NIVEL %d\n%s" % [level_id, level_name]
	end_overlay.visible = false
	combo_label.visible = false


func _on_score_changed(new_score: int, target_score: int) -> void:
	score_label.text = "%d / %d" % [new_score, target_score]


func _on_moves_changed(new_moves: int) -> void:
	moves_label.text = str(new_moves)


func _on_combo_changed(new_combo: int) -> void:
	if new_combo >= 2:
		combo_label.text = "COMBO x%d!" % new_combo
		combo_label.visible = true
	else:
		combo_label.visible = false


func _on_level_won(_level_id: int, final_score: int) -> void:
	end_title_label.text = "¡NIVEL COMPLETADO!"
	end_score_label.text = "Puntaje final: %d" % final_score
	end_overlay.visible = true


func _on_level_lost(_level_id: int, final_score: int) -> void:
	end_title_label.text = "SIN MOVIMIENTOS"
	end_score_label.text = "Puntaje: %d / %d" % [final_score, GameState.target_score]
	end_overlay.visible = true


func _on_restart_pressed() -> void:
	restart_requested.emit()
