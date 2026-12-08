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

@export_group("Détails")
## Couleur de base des ombres portées et des voiles (l'opacité est fixée à l'usage).
@export var ombre: Color = Color(0, 0, 0)
## Ombres bleutées des grandes cartes et des titres posés sur une image.
@export var ombre_teintee: Color = Color(0.027, 0.05, 0.094)
## Lueur bleue en haut à droite du fond des pages.
@export var lueur: Color = Color("#153449")
## Teinte chaude mêlée au cuivre dans les dégradés du bouton Jouer et de lecture.
@export var accent_chaud: Color = Color(1.0, 0.5, 0.25)
## Texte et icônes posés sur une vidéo ou une image.
@export var texte_sur_image: Color = Color.WHITE
## Logo de la barre latérale : dégradé clair → foncé, trait du dessin, halo.
@export var logo_clair: Color = Color("#ffd998")
@export var logo_fonce: Color = Color("#e47c46")
@export var logo_trait: Color = Color("#27190f")
@export var logo_halo: Color = Color(0.9, 0.51, 0.29)
@export_group("")

## Agrandit toute la typographie (Mode Canapé : environ 1,2).
@export var echelle: float = 1.0
## Élargit les marges autour des pages.
@export var marges: float = 1.0


# Teintes dérivées de la maquette (kit 1536 × 1060) : calculées à partir des
# jetons pour que Bleu Nuit, OLED et Canapé gardent le même dessin.

## Filet discret des panneaux et des barres (maquette : #B6C8E3 à 17 %).
func filet(opacite: float = 0.17) -> Color:
	return Color(texte_secondaire.lightened(0.2), opacite)


## Fond des champs et des petits boutons de la barre haute (#1B2B3B).
func champ() -> Color:
	return surface.lerp(surface_2, 0.4)


## Texte clair des entrées de navigation et du champ de recherche (#DBE4ED).
func texte_clair() -> Color:
	return texte_secondaire.lightened(0.55)


## Accent adouci des sélections : texte de l'entrée active, sous-titre de jeu (#FFC98F).
func accent_doux() -> Color:
	return anneau_focus
