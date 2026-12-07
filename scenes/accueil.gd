extends Control

# Écran provisoire de l'étape V0 : prouve que le projet démarre en plein écran.


func _unhandled_input(event: InputEvent) -> void:
	# Échap / B ferme l'appli, sinon impossible de sortir du plein écran.
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()
