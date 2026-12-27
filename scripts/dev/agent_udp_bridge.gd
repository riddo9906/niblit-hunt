extends Node

## Dev-only loopback UDP/JSON bridge for parallel live testing (Helium <-> Hydrogen).
## Ports (127.0.0.1 only):
##   42420: State broadcast (Game -> Agents)
##   42421: Hunter command channel (Helium -> Game)
##   42422: Boss command channel (Hydrogen -> Game)

const STATE_PORT := 42420
const HUNTER_STATE_PORT := 42423
const HUNTER_PORT := 42421
const BOSS_PORT := 42422
const LOOPBACK := "127.0.0.1"

@export var enabled := true
@export var broadcast_hz := 20.0

var _hunter_sock := PacketPeerUDP.new()
var _boss_sock := PacketPeerUDP.new()
var _state_sock := PacketPeerUDP.new()
var _hunter_state_sock := PacketPeerUDP.new()
var _tick := 0
var _accum := 0.0
var _player: Node = null
var _boss: Node = null

func _ready() -> void:
	if not enabled:
		set_process(false)
		return
	var err_h := _hunter_sock.bind(HUNTER_PORT, LOOPBACK)
	var err_b := _boss_sock.bind(BOSS_PORT, LOOPBACK)
	_state_sock.set_dest_address(LOOPBACK, STATE_PORT)
	_hunter_state_sock.set_dest_address(LOOPBACK, HUNTER_STATE_PORT)
	if err_h != OK or err_b != OK:
		push_warning("AgentUDPBridge: bind failed (hunter=%d, boss=%d)" % [err_h, err_b])
		set_process(false)
		return
	_resolve_actors()

func _exit_tree() -> void:
	_hunter_sock.close()
	_boss_sock.close()
	_state_sock.close()
	_hunter_state_sock.close()

func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player) or _boss == null or not is_instance_valid(_boss):
		_resolve_actors()
	_poll_hunter_commands()
	_poll_boss_commands()
	_accum += delta
	var interval := 1.0 / maxf(1.0, broadcast_hz)
	if _accum >= interval:
		_accum = 0.0
		_broadcast_state()

func _resolve_actors() -> void:
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		_player = players[0]
	var bosses := get_tree().get_nodes_in_group("monster")
	if not bosses.is_empty():
		_boss = bosses[0]

func _poll_hunter_commands() -> void:
	while _hunter_sock.get_available_packet_count() > 0:
		var raw := _hunter_sock.get_packet().get_string_from_utf8()
		var parsed = JSON.parse_string(raw)
		if typeof(parsed) != TYPE_DICTIONARY or _player == null:
			continue
		_apply_hunter_command(parsed)

func _poll_boss_commands() -> void:
	while _boss_sock.get_available_packet_count() > 0:
		var raw := _boss_sock.get_packet().get_string_from_utf8()
		var parsed = JSON.parse_string(raw)
		if typeof(parsed) != TYPE_DICTIONARY or _boss == null:
			continue
		_apply_boss_command(parsed)

func _apply_hunter_command(cmd: Dictionary) -> void:
	if cmd.has("first_person_attack_cam") and _player.has_method("set_first_person_attack_cam"):
		_player.set_first_person_attack_cam(bool(cmd["first_person_attack_cam"]))
	if cmd.has("move") and cmd["move"] is Array and cmd["move"].size() >= 2 and _player.has_method("set_agent_move"):
		var mv: Array = cmd["move"]
		_player.set_agent_move(Vector2(float(mv[0]), float(mv[1])))
	if cmd.has("dodge") and bool(cmd["dodge"]) and _player.has_method("trigger_agent_dodge"):
		var dvec := Vector2.ZERO
		if cmd.has("dodge_dir") and cmd["dodge_dir"] is Array and cmd["dodge_dir"].size() >= 2:
			var dv: Array = cmd["dodge_dir"]
			dvec = Vector2(float(dv[0]), float(dv[1]))
		_player.trigger_agent_dodge(dvec)
	if cmd.has("jump") and bool(cmd["jump"]) and _player.has_method("trigger_agent_jump"):
		_player.trigger_agent_jump()
	if (cmd.has("parry") and bool(cmd["parry"]) or cmd.has("tackle") and bool(cmd["tackle"])) and _player.has_method("trigger_agent_tackle"):
		_player.trigger_agent_tackle()
	if cmd.has("heal") and bool(cmd["heal"]) and _player.has_method("trigger_agent_heal"):
		_player.trigger_agent_heal()
	if cmd.has("attack_id") and String(cmd["attack_id"]) != "" and _player.has_method("trigger_agent_attack"):
		_player.trigger_agent_attack(String(cmd["attack_id"]))

func _apply_boss_command(cmd: Dictionary) -> void:
	if cmd.has("control_mode") and _boss.has_method("set_control_mode"):
		var mode_str := String(cmd["control_mode"]).to_upper()
		var mode_idx := 0
		if mode_str == "MANUAL":
			mode_idx = 1
		elif mode_str == "AGENT":
			mode_idx = 2
		_boss.set_control_mode(mode_idx)
	var move_vec := Vector2.ZERO
	if cmd.has("move") and cmd["move"] is Array and cmd["move"].size() >= 2:
		var mv: Array = cmd["move"]
		move_vec = Vector2(float(mv[0]), float(mv[1]))
	var facing_vec := Vector3.ZERO
	if cmd.has("facing") and cmd["facing"] is Array and cmd["facing"].size() >= 2:
		var fv: Array = cmd["facing"]
		facing_vec = Vector3(float(fv[0]), 0.0, float(fv[1]))
	if _boss.has_method("set_manual_move"):
		_boss.set_manual_move(move_vec, facing_vec)
	if cmd.has("attack_id") and String(cmd["attack_id"]) != "" and _boss.has_method("trigger_attack"):
		_boss.trigger_attack(String(cmd["attack_id"]))

func _broadcast_state() -> void:
	_tick += 1
	var hunter_data := {}
	if _player != null and is_instance_valid(_player):
		hunter_data = {
			"pos": [_player.global_position.x, _player.global_position.y, _player.global_position.z],
			"yaw": _player.rotation.y,
			"hp": int(_player.hp) if "hp" in _player else 0,
			"max_hp": int(_player.max_hp) if "max_hp" in _player else 100,
			"stamina": float(_player.stamina) if "stamina" in _player else 0.0,
			"can_vault": _player.can_vault() if _player.has_method("can_vault") else false,
			"state": int(_player.state) if "state" in _player else 0,
			"active_attack": String(_player.current_move_id) if "current_move_id" in _player else ""
		}
	var boss_data := {}
	if _boss != null and is_instance_valid(_boss):
		boss_data = {
			"id": _boss.name,
			"pos": [_boss.global_position.x, _boss.global_position.y, _boss.global_position.z],
			"yaw": _boss.rotation.y,
			"hp": int(_boss.hp) if "hp" in _boss else 0,
			"state": int(_boss.state) if "state" in _boss else 0,
			"control_mode": int(_boss.control_mode) if "control_mode" in _boss else 0,
			"active_attack": String(_boss.current_attack_id) if "current_attack_id" in _boss else "",
			"available_attacks": _boss.get_available_attacks() if _boss.has_method("get_available_attacks") else []
		}
	var payload := JSON.stringify({
		"tick": _tick,
		"hunter": hunter_data,
		"boss": boss_data
	})
	var buf := payload.to_utf8_buffer()
	_state_sock.put_packet(buf)
	_hunter_state_sock.put_packet(buf)
