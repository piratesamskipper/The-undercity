class_name StylePierre
extends StyleBox
## Fond de bouton illustré (dalle de pierre) : l'image est mise à la hauteur du bouton, ses deux bouts gardent
## leurs proportions et seul le milieu s'étire en largeur. Un skin de bouton = une autre image.

var texture: Texture2D
var bout := 100.0           # largeur des bouts dans l'image, en pixels de l'image
var teinte := Color.WHITE   # appuyé : plus sombre ; désactivé : grisé


static func creer(chemin: String, bout_src: float, mod := Color.WHITE) -> StylePierre:
	var s := StylePierre.new()
	s.texture = load(chemin)
	s.bout = bout_src
	s.teinte = mod
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 6
	s.content_margin_bottom = 8
	return s


func _draw(ci: RID, r: Rect2) -> void:
	if texture == null:
		return
	var w := float(texture.get_width())
	var h := float(texture.get_height())
	var s := r.size.y / h
	var e := minf(bout * s, r.size.x * 0.45)
	var rid := texture.get_rid()
	RenderingServer.canvas_item_add_texture_rect_region(ci, Rect2(r.position, Vector2(e, r.size.y)), rid,
		Rect2(0, 0, bout, h), teinte)
	RenderingServer.canvas_item_add_texture_rect_region(ci, Rect2(r.position.x + e, r.position.y, r.size.x - 2 * e, r.size.y),
		rid, Rect2(bout, 0, w - 2 * bout, h), teinte)
	RenderingServer.canvas_item_add_texture_rect_region(ci, Rect2(r.end.x - e, r.position.y, e, r.size.y), rid,
		Rect2(w - bout, 0, bout, h), teinte)
