extends CanvasLayer
## Écran de game over (locomotive détruite) : la partie est mise en
## pause par main.gd (get_tree().paused), et cette scène
## (PROCESS_MODE_WHEN_PAUSED) reste interactive.
## Le bouton « Menu principal » demande le retour au menu principal.

## Émis quand le joueur choisit de revenir au menu principal.
signal menu_requested


func _ready() -> void:
	$FullScreen/Center/Panel/MenuButton.pressed.connect(func() -> void: menu_requested.emit())
