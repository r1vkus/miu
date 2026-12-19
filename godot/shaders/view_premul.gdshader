// The character's viewport texture has premultiplied colours (drawn over empty transparency); plain mix would multiply
// by alpha twice and darken every soft edge. The fade (modulate.a) has to scale the colour too.
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;
varying float fade;
void vertex() { fade = COLOR.a; }
void fragment() { COLOR = texture(TEXTURE, UV) * fade; }
