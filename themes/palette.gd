class_name Palette
extends Resource
## Jetons de couleur et d'échelle d'un thème (voir le tableau de CLAUDE.md).

@export var nom: String = ""
@export var fond: Color
@export var surface: Color
@export var surface_2: Color
@export var bordure: Color
@export var texte: Color
@export var texte_secondaire: Color
@export var accent: Color
@export var texte_sur_accent: Color
@export var anneau_focus: Color
## Agrandit toute la typographie (Mode Canapé : environ 1,2).
@export var echelle: float = 1.0
## Élargit les marges autour des pages.
@export var marges: float = 1.0
