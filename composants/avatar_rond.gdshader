// Masque rond, bord adouci d'un pixel : l'image d'avatar (carrée) devient un disque.
shader_type canvas_item;

void fragment() {
	float d = length(UV - vec2(0.5));
	float bord = max(fwidth(d), 0.001);
	COLOR = texture(TEXTURE, UV);
	COLOR.a *= 1.0 - smoothstep(0.5 - bord, 0.5, d);
}
