extends Node
## Spike: one host and N clients as separate processes over ENet on localhost.
## Run: bash tools/net_probe.sh 3
## Measures snapshot bandwidth and checks that every client ends with the same
## ground state as the host. Reference only.

const SNAPSHOT_HZ: int = 20
const GRID_HZ: int = 5
const CLOUDS: int = 12
const CELLS: int = 96 * 96
const RUN_SECONDS: float = 8.0
const CLOUD_BYTES: int = 12

var role: String = "host"
var port: int = 24555
var want_clients: int = 3
var tick: int = 0
var started: bool = false
var grid: PackedByteArray = PackedByteArray()
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var bytes_in: int = 0
var snapshots_in: int = 0
var hashes_ok: int = 0
var clients_done: int = 0


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var kv: PackedStringArray = arg.trim_prefix("--").split("=")
		match kv[0]:
			"role": role = kv[1]
			"port": port = kv[1].to_int()
			"clients": want_clients = kv[1].to_int()
	grid.resize(CELLS)
	rng.seed = 7
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, 3) if role == "host" else peer.create_client("127.0.0.1", port)
	if err != OK:
		printerr("net: %s could not start: %s" % [role, error_string(err)])
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer
	get_tree().create_timer(RUN_SECONDS + 12.0).timeout.connect(_give_up)


func _physics_process(_delta: float) -> void:
	if role != "host":
		return
	if not started:
		started = multiplayer.get_peers().size() >= want_clients
		return
	tick += 1
	if tick > int(RUN_SECONDS * 60.0):
		if tick == int(RUN_SECONDS * 60.0) + 1:
			_finish.rpc(hash(grid))
		return
	if tick % (60 / SNAPSHOT_HZ) == 0:
		_snapshot.rpc(_encode_clouds())
	if tick % (60 / GRID_HZ) == 0:
		_grid_delta.rpc(_mutate_grid(150))


func _encode_clouds() -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(2 + CLOUDS * CLOUD_BYTES)
	out.encode_u16(0, tick & 0xFFFF)
	for i: int in CLOUDS:
		var at: int = 2 + i * CLOUD_BYTES
		var t: float = float(tick) / 60.0 + float(i)
		out.encode_u8(at, i)
		out.encode_s16(at + 1, roundi(sin(t) * 2000.0))
		out.encode_s16(at + 3, 420)
		out.encode_s16(at + 5, roundi(cos(t) * 2000.0))
		out.encode_u8(at + 7, tick % 100)
		out.encode_u32(at + 8, 0)
	return out


func _mutate_grid(changes: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(changes * 3)
	for c: int in changes:
		var i: int = rng.randi_range(0, CELLS - 1)
		var v: int = rng.randi_range(0, 255)
		grid[i] = v
		out.encode_u16(c * 3, i)
		out.encode_u8(c * 3 + 2, v)
	return out


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _snapshot(data: PackedByteArray) -> void:
	bytes_in += data.size()
	snapshots_in += 1


@rpc("authority", "call_remote", "reliable", 2)
func _grid_delta(data: PackedByteArray) -> void:
	bytes_in += data.size()
	for c: int in data.size() / 3:
		grid[data.decode_u16(c * 3)] = data.decode_u8(c * 3 + 2)


@rpc("authority", "call_remote", "reliable", 2)
func _finish(host_hash: int) -> void:
	var same: bool = hash(grid) == host_hash
	print("net: client %d  snapshots %d/%d  %.1f KB/s payload  ground matches host: %s" % [
		multiplayer.get_unique_id(), snapshots_in, int(RUN_SECONDS * SNAPSHOT_HZ),
		float(bytes_in) / RUN_SECONDS / 1024.0, same])
	_report_done.rpc_id(1, same)
	await get_tree().create_timer(0.3).timeout
	get_tree().quit(0 if same else 1)


@rpc("any_peer", "call_remote", "reliable", 2)
func _report_done(same: bool) -> void:
	clients_done += 1
	hashes_ok += 1 if same else 0
	if clients_done == want_clients:
		print("net: host saw %d clients, %d matching" % [clients_done, hashes_ok])
		get_tree().quit(0 if hashes_ok == want_clients else 1)


func _give_up() -> void:
	printerr("net: %s timed out" % role)
	get_tree().quit(1)
