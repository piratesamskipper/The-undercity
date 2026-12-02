extends Node
## Sons du jeu (autoload « Sons »). Joue res://sons/<nom>.ogg (ou .wav) s'il existe, sinon rien.
## Pour ajouter un son : déposer le fichier sous le bon nom dans jeu/sons/ (voir jeu/sons/LISEZMOI.md).

const NB_VOIX := 10
const ECART_MIN := 0.06   # même son rejoué au plus toutes les 60 ms (évite la cacophonie à x3)

var _voix: Array = []
var _cache := {}
var _dernier := {}


func _ready() -> void:
	for i in NB_VOIX:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voix.append(p)


func _flux(nom: String) -> AudioStream:
	if not _cache.has(nom):
		_cache[nom] = null
		for ext in ["ogg", "wav", "mp3"]:
			var chemin := "res://sons/%s.%s" % [nom, ext]
			if ResourceLoader.exists(chemin):
				_cache[nom] = load(chemin)
				break
	return _cache[nom]


## Joue un son par son nom, avec une légère variation de hauteur pour éviter la répétition.
func jouer(nom: String, volume_db := 0.0, variation := 0.08) -> void:
	var flux := _flux(nom)
	if flux == null:
		return
	var t := Time.get_ticks_msec() / 1000.0
	if t - float(_dernier.get(nom, -1.0)) < ECART_MIN:
		return
	_dernier[nom] = t
	for p in _voix:
		if not p.playing:
			p.stream = flux
			p.volume_db = volume_db
			p.pitch_scale = 1.0 + randf_range(-variation, variation)
			p.play()
			return
