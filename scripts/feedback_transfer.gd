extends Node
## Envoie un retour à la fois, indépendamment des ordres et de leurs reçus.

signal delivered(id: String)

const Feedback = preload("res://scripts/feedback.gd")
const Store = preload("res://scripts/feedback_store.gd")
const RETRY_MS := 8000

var store := Store.new()
var server_folder := ""
var _sending := ""
var _next_send := 0

@onready var _session := get_parent()


func enqueue(report: Dictionary, png: PackedByteArray) -> Error:
	var error := store.enqueue(report, png)
	if error == OK and _sending.is_empty():
		_next_send = 0
	return error


func disconnected() -> void:
	_sending = ""
	_next_send = 0


func _process(_delta: float) -> void:
	if _session.state != "connected":
		return
	var now := Time.get_ticks_msec()
	if now < _next_send:
		return
	var next := store.oldest()
	if next.is_empty():
		_sending = ""
		_next_send = now + 1000
		return
	var report: Dictionary = next["report"]
	_sending = report["id"]
	_next_send = now + RETRY_MS
	# ENet fragmente le paquet fiable. Un canal dédié garde les ordres et les états indépendants.
	_receive.rpc_id(1, JSON.stringify(report), next["png"])


@rpc("any_peer", "call_remote", "reliable", 1)
func _receive(json: String, png: PackedByteArray) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if server_folder.is_empty() or not _session._seats.has(sender):
		return
	if json.length() > Feedback.JSON_LIMIT or json.to_utf8_buffer().size() > Feedback.JSON_LIMIT:
		return
	var report: Variant = JSON.parse_string(json)
	if not report is Dictionary or not Feedback.valid_report(report):
		return
	var written := Store.receive(server_folder, report, png, _session._seats[sender])
	_receipt.rpc_id(sender, report["id"], written)


@rpc("authority", "call_remote", "reliable", 1)
func _receipt(id: String, written: bool) -> void:
	if _session.state != "connected" or _sending.is_empty() or id != _sending or not written:
		return
	if store.acknowledge(id):
		_sending = ""
		_next_send = 0
	delivered.emit(id)
