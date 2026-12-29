extends Node

signal face_ready(card_id: String, texture: Texture2D)

const Booster := preload("res://game/cards/openpack_booster.gd")
const ART_URL_PREFIX := "https://images.pokemontcg.io/sv8/"
const MAX_REQUESTS := 6
const MAX_CACHED_FACES := 12

var _requests: Dictionary[String, HTTPRequest] = {}
var _faces: Dictionary[String, Texture2D] = {}


func get_cached_face(card_id: String) -> Texture2D:
	var face := _faces.get(card_id) as Texture2D
	if face == null:
		face = Booster.load_high_resolution_face(card_id)
	if face != null:
		_remember_face(card_id, face)
	return face


func request_face(card: Dictionary) -> void:
	var id := str(card.get("id", ""))
	if id.is_empty() or _faces.has(id) or _requests.has(id):
		return
	var local := Booster.load_high_resolution_face(id)
	if local != null:
		_cache_face(id, local)
		return
	if OS.has_feature("offline_artwork"):
		return
	var url := str(card.get("image", ""))
	if not url.begins_with(ART_URL_PREFIX) or not url.ends_with("_hires.png"):
		return
	if _requests.size() >= MAX_REQUESTS:
		var oldest: String = _requests.keys()[0]
		var obsolete: HTTPRequest = _requests[oldest]
		_requests.erase(oldest)
		obsolete.cancel_request()
		obsolete.queue_free()
	var request := HTTPRequest.new()
	request.timeout = 6.0
	request.body_size_limit = 4_000_000
	request.max_redirects = 0
	request.use_threads = true
	add_child(request)
	_requests[id] = request
	request.request_completed.connect(_on_response.bind(id, request))
	if request.request(url) != OK:
		_requests.erase(id)
		request.queue_free()


func _on_response(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray,
		id: String, request: HTTPRequest) -> void:
	if _requests.get(id) != request:
		return
	_requests.erase(id)
	request.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var image := Image.new()
	if image.load_png_from_buffer(body) == OK:
		_cache_face(id, ImageTexture.create_from_image(image))


func _cache_face(id: String, texture: Texture2D) -> void:
	_remember_face(id, texture)
	face_ready.emit(id, texture)


func _remember_face(id: String, texture: Texture2D) -> void:
	_faces.erase(id)
	_faces[id] = texture
	if _faces.size() > MAX_CACHED_FACES:
		_faces.erase(_faces.keys()[0])
