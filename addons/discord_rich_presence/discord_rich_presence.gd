class_name DiscordRichPresence
extends Node
## Discord Rich Presence over Windows local IPC. No GDExtension or Game SDK.
##
## Talks directly to the Discord client over its local IPC channel.
## A frame is [opcode u32][length u32] in little endian, then a JSON body.
## Handshake with your application id (op 0), then SET_ACTIVITY (op 1)
## when the presence changes.
##
## Windows PowerShell relays raw bytes to the local named pipe without a
## visible console. Direct FileAccess remains a fallback. Unsupported
## platforms and headless runs do nothing.
##
## Usage:
##     var presence := DiscordRichPresence.new()
##     presence.app_id = "1234567890123456789"
##     add_child(presence)
##     presence.set_activity({"details": "In the Hub", "state": "Level 12"})

## Emitted when the handshake completes. [param user] is the Discord user
## object (id, username, ...).
signal presence_connected(user: Dictionary)
## Emitted when the connection drops. The client retries by itself.
signal presence_disconnected

const _OP_HANDSHAKE: int = 0
const _OP_FRAME: int = 1
const _OP_CLOSE: int = 2
const _OP_PING: int = 3
const _OP_PONG: int = 4
## Discord can serve several IPC endpoints (main client, PTB, Canary).
const _MAX_PIPE_INDEX: int = 9
## Delay before looking for Discord again after a failure.
const _RETRY_SECONDS: float = 20.0
const _BUSY_RETRY_SECONDS := 2.5
const _BUSY_WINDOW_SECONDS := 60.0
const _REPLY_SECONDS := 10.0
const _REFRESH_SECONDS := 60.0
const _MAX_PAYLOAD := 1024 * 1024
const _RELAY_BACKOFF := 60.0

# Only the numeric game PID is interpolated. All RPC data travels over binary
# stdio. Pin the parent handle and exit on EOF, game exit or a missed refresh.
const _RELAY_SCRIPT := """
$ErrorActionPreference = 'Stop'
$pipe = $null
$parent = $null
try {
    $parent = [Diagnostics.Process]::GetProcessById(%d)
    $null = $parent.Handle
    $pipe = [IO.Pipes.NamedPipeClientStream]::new('.', 'discord-ipc-0', [IO.Pipes.PipeDirection]::InOut, [IO.Pipes.PipeOptions]::Asynchronous)
    $pipe.Connect(2000)
    $reader = [Console]::OpenStandardInput()
    $writer = [Console]::OpenStandardOutput()
    $up = [byte[]]::new(4096)
    $down = [byte[]]::new(4096)
    $fromGame = $reader.ReadAsync($up, 0, $up.Length)
    $fromDiscord = $pipe.ReadAsync($down, 0, $down.Length)
    $idle = [Diagnostics.Stopwatch]::StartNew()
    while (!$parent.HasExited -and $idle.Elapsed.TotalSeconds -lt 90) {
        $null = [Threading.Tasks.Task]::WaitAny([Threading.Tasks.Task[]]@($fromGame, $fromDiscord), 250)
        if ($fromGame.IsCompleted) {
            $n = $fromGame.Result
            if (!$n -or !$pipe.WriteAsync($up, 0, $n).Wait(3000)) { break }
            $idle.Restart()
            $fromGame = $reader.ReadAsync($up, 0, $up.Length)
        }
        if ($fromDiscord.IsCompleted) {
            $n = $fromDiscord.Result
            if (!$n -or !$writer.WriteAsync($down, 0, $n).Wait(3000)) { break }
            $fromDiscord = $pipe.ReadAsync($down, 0, $down.Length)
        }
    }
} catch {
    [Console]::Error.WriteLine('Discord IPC relay unavailable')
    exit 1
} finally {
    if ($pipe) { $pipe.Dispose() }
    if ($parent) { $parent.Dispose() }
}
"""

## Your Discord application id (from the Developer Portal). Set it before
## add_child, or call connect_now() after changing it.
@export var app_id: String = ""

var _pipe: FileAccess
var _ready_received: bool = false
var _wanted_activity: Dictionary = {}
var _activity_dirty: bool = false
var _retry_left: float = 0.0
var _nonce: int = 0
var _worker: Thread
var _retired: Array[Thread] = []
var _pending_nonce := ""
var _reply_left := 0.0
var _refresh_left := 0.0
var _open_failures := 0
var _open_elapsed := 0.0
var _relay_pid := 0
var _relay_stderr: FileAccess
var _relay_backoff := 0.0
var _using_relay := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	connect_now()


func _exit_tree() -> void:
	_drop()
	_reap_workers()


func _process(delta: float) -> void:
	_reap_workers()
	_relay_backoff = maxf(0.0, _relay_backoff - delta)
	if _relay_pid and not OS.is_process_running(_relay_pid):
		_relay_pid = 0
		_relay_stderr = null
		if _using_relay:
			print("Discord IPC: relay exited")
			_drop()
	if _pipe == null:
		if _open_failures > 0:
			_open_elapsed += delta
		_retry_left -= delta
		if _retry_left <= 0.0:
			_retry_left = _RETRY_SECONDS
			_try_connect()
		return
	if _worker:
		if _worker.is_alive():
			_reply_left -= delta
			if _reply_left <= 0.0:
				print("Discord IPC: timed out waiting for ", "SET_ACTIVITY" if _ready_received else "READY")
				_drop()
			return
		var reply: Dictionary = _worker.wait_to_finish()
		_worker = null
		if reply.has("failure"):
			print("Discord IPC: ", reply.failure)
			_drop()
			return
		_handle_frame(reply.op, reply.body)
		if _pipe == null or not _ready_received:
			return
	# An idle pipe may disappear without CLOSE when Discord restarts.
	_refresh_left -= delta
	if _activity_dirty or (_refresh_left <= 0.0 and not _wanted_activity.is_empty()):
		_activity_dirty = false
		_pending_nonce = str(_nonce)
		_nonce += 1
		_reply_left = _REPLY_SECONDS
		var args := {"pid": OS.get_process_id()}
		args["activity"] = null if _wanted_activity.is_empty() else _wanted_activity
		print("Discord IPC: SET_ACTIVITY nonce=", _pending_nonce, " details=", _wanted_activity.get("details", "<clear>"))
		_send(_OP_FRAME, {"cmd": "SET_ACTIVITY", "args": args, "nonce": _pending_nonce})


## Restart the connection cycle, dropping the current connection if any.
## Safe to call at any time, needed after changing app_id.
func connect_now() -> void:
	_drop()
	_open_failures = 0
	_open_elapsed = 0.0
	var supported := _supported()
	set_process(supported)
	if not supported:
		print("Discord IPC: disabled os=", OS.get_name(), " display=", DisplayServer.get_name())
		return
	# Start here even if the first idle tick is delayed. Arm the normal retry
	# before attempting, just as _process does on later attempts.
	_retry_left = _RETRY_SECONDS
	_try_connect()


## Ask Discord to show [param activity] (the SET_ACTIVITY activity object:
## details, state, timestamps, assets, party, ...). Remembered across
## reconnects, and safe to call while Discord is closed.
func set_activity(activity: Dictionary) -> void:
	_wanted_activity = activity
	_activity_dirty = true


## Remove the presence but keep the connection.
func clear_activity() -> void:
	set_activity({})


func _supported() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	return OS.get_name() == "Windows"


func _open_endpoint(index: int) -> FileAccess:
	var path: String = "\\\\?\\pipe\\discord-ipc-%d" % index
	return FileAccess.open(path, FileAccess.READ_WRITE)


func _launch_relay() -> Dictionary:
	var system_root := OS.get_environment("SystemRoot")
	if not system_root.is_absolute_path():
		print("Discord IPC: missing or invalid SystemRoot")
		return {}
	var exe := system_root.path_join("System32/WindowsPowerShell/v1.0/powershell.exe")
	if not FileAccess.file_exists(exe):
		print("Discord IPC: system PowerShell not found")
		return {}
	# Godot 4.7.2 uses CREATE_NO_WINDOW and redirects all three handles.
	print("Discord IPC: calling execute_with_pipe")
	var result := OS.execute_with_pipe(exe, PackedStringArray([
		"-NoLogo", "-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden",
		"-Command", _RELAY_SCRIPT % OS.get_process_id()
	]), true)
	if not result.has("stdio"):
		print("Discord IPC: execute_with_pipe returned no stdio")
	return result


func _try_connect() -> void:
	if app_id.is_empty():
		print("Discord IPC: connection skipped, empty app ID")
		return
	if not _supported():
		print("Discord IPC: connection skipped, unsupported platform or display")
		return
	if _retired.size() >= 2:
		print("Discord IPC: waiting for previous workers to exit")
		return
	if _relay_pid == 0 and _relay_backoff <= 0.0:
		_relay_backoff = _RELAY_BACKOFF
		print("Discord IPC: attempting local relay")
		var child := _launch_relay()
		if child.get("stdio") is FileAccess and child.has("pid"):
			_relay_pid = child.pid
			_relay_stderr = child.get("stderr")
			_using_relay = true
			print("Discord IPC: started local relay pid=", _relay_pid)
			_attach(child.stdio)
			return
		print("Discord IPC: relay unavailable, trying direct pipes")
	elif _open_failures == 0:
		print("Discord IPC: direct fallback, relay pid=", _relay_pid, " cooldown=", _relay_backoff)
	var first_error := OK
	for index: int in _MAX_PIPE_INDEX + 1:
		var pipe := _open_endpoint(index)
		if pipe == null:
			if index == 0:
				first_error = FileAccess.get_open_error()
			continue
		print("Discord IPC: opened endpoint ", index)
		_attach(pipe)
		return
	# Phoenix can leave all pipe instances busy between clients. Retry the
	# entire scan even when no pipe opened and no handshake worker started.
	_open_failures += 1
	if _open_elapsed < _BUSY_WINDOW_SECONDS:
		_retry_left = _BUSY_RETRY_SECONDS
	if _open_failures <= 10 or _open_failures % 10 == 0:
		print("Discord IPC: no endpoint open, attempt ", _open_failures,
				", endpoint 0: ", error_string(first_error), ", retry in ", _retry_left, "s")


func _attach(pipe: FileAccess) -> void:
	# Launching PowerShell alone says nothing about endpoint availability.
	if not _using_relay:
		_open_failures = 0
		_open_elapsed = 0.0
	_pipe = pipe
	_ready_received = false
	_reply_left = _REPLY_SECONDS
	_send(_OP_HANDSHAKE, {"v": 1, "client_id": app_id})


# FileAccess on a raw Windows pipe uses file seeks for get_length(). A
# connected stream can have no seekable length even with a reply pending.
# Give one worker exclusive access until this request has its reply. The
# worker owns its pipe reference and never touches the Node or SceneTree.
static func _read_exact(pipe, count: int) -> PackedByteArray:
	var result := PackedByteArray()
	while result.size() < count:
		var part: PackedByteArray = pipe.get_buffer(count - result.size())
		if part.is_empty():
			break
		result.append_array(part)
	return result


static func _exchange(pipe, op: int, payload: PackedByteArray, nonce: String) -> Dictionary:
	if not _write(pipe, op, payload):
		return {"failure": "write failed"}
	# Skip unrelated events and stale replies, with a bound on unsolicited frames.
	for i in 32:
		var header := _read_exact(pipe, 8)
		if header.size() != 8:
			return {"failure": "short header"}
		var reply_op := header.decode_u32(0)
		var length := header.decode_u32(4)
		if length > _MAX_PAYLOAD:
			return {"failure": "oversized reply"}
		var bytes := _read_exact(pipe, length)
		if bytes.size() != length:
			return {"failure": "short payload"}
		if reply_op == _OP_PING:
			if not _write(pipe, _OP_PONG, bytes):
				return {"failure": "pong failed"}
			continue
		if reply_op != _OP_FRAME and reply_op != _OP_CLOSE:
			continue
		var body: Variant = JSON.parse_string(bytes.get_string_from_utf8())
		if not body is Dictionary:
			return {"failure": "invalid reply"}
		if reply_op == _OP_CLOSE or body.get("evt") == "ERROR":
			return {"op": reply_op, "body": body}
		if op == _OP_HANDSHAKE:
			if body.get("cmd") == "DISPATCH" and body.get("evt") == "READY":
				return {"op": reply_op, "body": body}
		elif body.get("cmd") == "SET_ACTIVITY" and body.get("nonce") == nonce:
			return {"op": reply_op, "body": body}
	return {"failure": "too many unrelated frames"}


func _handle_frame(op: int, body: Dictionary) -> void:
	if op == _OP_CLOSE:
		print("Discord IPC: closed, code ", body.get("code", "unknown"))
		_drop()
		return
	if op != _OP_FRAME:
		return
	var data: Variant = body.get("data")
	if body.get("evt") == "ERROR":
		print("Discord IPC: refused, code ", data.get("code", "unknown") if data is Dictionary else "unknown")
		_drop()
	elif not _ready_received and body.get("evt") == "READY" and body.get("cmd") == "DISPATCH":
		_open_failures = 0
		_open_elapsed = 0.0
		_ready_received = true
		_activity_dirty = true
		print("Discord IPC: READY")
		var user: Variant = data.get("user") if data is Dictionary else null
		presence_connected.emit(user if user is Dictionary else {})
	elif body.get("cmd") == "SET_ACTIVITY" and body.get("nonce") == _pending_nonce:
		print("Discord IPC: activity acknowledged nonce=", _pending_nonce,
				" details=", data.get("details", "<none>") if data is Dictionary else "<none>")
		_pending_nonce = ""
		_refresh_left = _REFRESH_SECONDS


func _send(op: int, body: Dictionary) -> void:
	var payload := JSON.stringify(body, "", false).to_utf8_buffer()
	_worker = Thread.new()
	var err := _worker.start(_exchange.bind(_pipe, op, payload, _pending_nonce))
	if err != OK:
		print("Discord IPC: worker start failed: ", error_string(err))
		_worker = null
		_drop()


static func _write(pipe, op: int, payload: PackedByteArray) -> bool:
	var packet := PackedByteArray()
	packet.resize(8)
	packet.encode_u32(0, op)
	packet.encode_u32(4, payload.size())
	packet.append_array(payload)
	if not pipe.store_buffer(packet):
		return false
	pipe.flush()
	return pipe.get_error() == OK


# FileAccess has no cancellation API. Never close a handle under a reader or
# join a blocked worker on the game thread. Bound retries on silent endpoints.
func _reap_workers() -> void:
	for index in range(_retired.size() - 1, -1, -1):
		if not _retired[index].is_alive():
			_retired[index].wait_to_finish()
			_retired.remove_at(index)


func _drop() -> void:
	if _worker:
		_retired.append(_worker)
		_worker = null
	_pipe = null
	_pending_nonce = ""
	if _ready_received:
		_ready_received = false
		presence_disconnected.emit()
	_retry_left = _RETRY_SECONDS
	if _using_relay:
		# Give the direct transport a turn before another PowerShell launch.
		_using_relay = false
		_relay_backoff = _RELAY_BACKOFF
		_retry_left = 0.0
