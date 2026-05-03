extends Node3D
class_name SmartLight2

# Smart Light Controller with HTTP-Only Communication
# 테스트/배포 모드 설정
@export_group("연결 모드")
@export var local_test_mode: bool = false
@export var debug_mode: bool = true

# Azure IoT Hub 연결 정보
@export_group("Azure IoT 설정")
@export var device_id: String = "smart_light_01"

# 전등 관련 노드들
@onready var light_bulb_mesh: MeshInstance3D = $LightBulbMesh
@onready var light_source: OmniLight3D = $OmniLight3D

# HTTP 요청 노드들
var telemetry_http: HTTPRequest
var twin_update_http: HTTPRequest

# 전등 상태
var is_light_on: bool = false
var brightness: float = 1.0
var light_color: Color = Color.WHITE
var temperature: float = 25.0

# Azure IoT Hub 통신 관련
var iot_hub_hostname: String
var shared_access_key: String = ""
var api_version: String = "2020-03-13"

# 연결 상태 관리
var is_connected_to_iot: bool = false
var connection_retry_count: int = 0
var max_retry_attempts: int = 3
var device_online_status: bool = false

# HTTP 요청 상태 관리
var telemetry_in_progress: bool = false
var twin_update_in_progress: bool = false

# 타이머들
var telemetry_timer: Timer
var twin_sync_timer: Timer

# 머티리얼
var light_on_material: StandardMaterial3D
var light_off_material: StandardMaterial3D

func _ready():
	debug_print("=== Smart Light HTTP-Only 초기화 시작 ===")
	debug_print("모드: " + ("로컬 테스트" if local_test_mode else "Azure IoT Hub (HTTP-Only)"))
	
	setup_light_materials()
	
	if local_test_mode:
		setup_local_test_mode()
	else:
		setup_azure_http_mode()
	
	debug_print("=== Smart Light 초기화 완료 ===")

func setup_local_test_mode():
	"""로컬 테스트 모드 설정"""
	debug_print("🏠 로컬 테스트 모드로 설정됨")
	show_help()
	
	var local_timer = Timer.new()
	local_timer.wait_time = 5.0
	local_timer.autostart = true
	local_timer.timeout.connect(_log_local_status)
	add_child(local_timer)

func setup_azure_http_mode():
	"""Azure IoT HTTP 모드 설정"""
	debug_print("🌐 Azure IoT Hub HTTP 모드로 설정됨")
	
	if not parse_connection_string():
		debug_print("❌ 연결 문자열 파싱 실패")
		return
	
	test_sas_token_generation()
	create_http_request_nodes()
	setup_timers()
	ready_monitor_performance()
	ready_auto_reconnect()
	show_help()

func create_http_request_nodes():
	"""HTTP 요청 노드들 생성"""
	debug_print("🌐 HTTP 요청 노드들 생성 중...")
	
	telemetry_http = HTTPRequest.new()
	telemetry_http.name = "TelemetryHTTP"
	telemetry_http.timeout = 15.0
	telemetry_http.request_completed.connect(_on_telemetry_completed)
	add_child(telemetry_http)
	
	twin_update_http = HTTPRequest.new()
	twin_update_http.name = "TwinUpdateHTTP"
	twin_update_http.timeout = 10.0
	twin_update_http.request_completed.connect(_on_twin_update_completed)
	add_child(twin_update_http)
	
	debug_print("✅ HTTP 노드들 생성 완료")

func parse_connection_string() -> bool:
	"""연결 문자열 파싱"""
	debug_print("🔗 연결 문자열 파싱 중...")
	
	var parts = device_connection_string.split(";")
	var hostname_found = false
	var device_id_found = false
	var key_found = false
	
	for part in parts:
		var trimmed_part = part.strip_edges()
		if trimmed_part.begins_with("HostName="):
			iot_hub_hostname = trimmed_part.substr(9)
			hostname_found = true
		elif trimmed_part.begins_with("DeviceId="):
			device_id = trimmed_part.substr(9)
			device_id_found = true
		elif trimmed_part.begins_with("SharedAccessKey="):
			shared_access_key = trimmed_part.substr(16)
			key_found = true
	
	debug_print("✅ HostName: " + iot_hub_hostname)
	debug_print("✅ Device ID: " + device_id)
	debug_print("✅ Key length: " + str(shared_access_key.length()))
	
	return hostname_found and device_id_found and key_found

func setup_light_materials():
	"""전등 머티리얼 설정"""
	light_on_material = StandardMaterial3D.new()
	light_on_material.emission_enabled = true
	light_on_material.emission = Color.YELLOW
	light_on_material.emission_energy = 2.0
	light_on_material.albedo_color = Color.WHITE
	
	light_off_material = StandardMaterial3D.new()
	light_off_material.emission_enabled = false
	light_off_material.albedo_color = Color.GRAY
	
	update_light_visual()

func setup_timers():
	"""타이머 설정"""
	telemetry_timer = Timer.new()
	telemetry_timer.wait_time = 30.0
	telemetry_timer.autostart = true
	telemetry_timer.timeout.connect(_send_telemetry)
	add_child(telemetry_timer)
	
	twin_sync_timer = Timer.new()
	twin_sync_timer.wait_time = 60.0
	twin_sync_timer.autostart = true
	twin_sync_timer.timeout.connect(_sync_device_twin)
	add_child(twin_sync_timer)
	
	# 즉시 Device Twin 업데이트 (온라인 상태 알리기)
	call_deferred("update_device_twin_status")

# =============================================================================
# HMAC-SHA256 구현
# =============================================================================

func generate_sas_token() -> String:
	"""SAS 토큰 생성"""
	if local_test_mode:
		return "local_test_token"
	
	if shared_access_key == "":
		debug_print("❌ SharedAccessKey가 없습니다")
		return ""
	
	var resource_uri = iot_hub_hostname + "/devices/" + device_id
	var encoded_resource_uri = resource_uri.uri_encode()
	var expiry = Time.get_unix_time_from_system() + 3600
	
	var string_to_sign = encoded_resource_uri + "\n" + str(int(expiry))
	var signature = generate_hmac_sha256_correct(string_to_sign, shared_access_key)
	
	if signature == "":
		debug_print("❌ 서명 생성 실패")
		return ""
	
	var encoded_signature = signature.uri_encode()
	var sas_token = "SharedAccessSignature sr=%s&sig=%s&se=%d" % [encoded_resource_uri, encoded_signature, int(expiry)]
	
	return sas_token

func generate_hmac_sha256_correct(message: String, key: String) -> String:
	"""HMAC-SHA256 생성"""
	var hmac_context = HMACContext.new()
	
	var key_bytes = Marshalls.base64_to_raw(key)
	if key_bytes.size() == 0:
		debug_print("❌ Key 디코딩 실패")
		return ""
	
	var message_bytes = message.to_utf8_buffer()
	
	var err = hmac_context.start(HashingContext.HASH_SHA256, key_bytes)
	if err != OK:
		debug_print("❌ HMAC 초기화 실패: " + str(err))
		return ""
	
	err = hmac_context.update(message_bytes)
	if err != OK:
		debug_print("❌ HMAC 업데이트 실패: " + str(err))
		return ""
	
	var hmac_result = hmac_context.finish()
	if hmac_result.size() == 0:
		debug_print("❌ HMAC 결과 획득 실패")
		return ""
	
	return Marshalls.raw_to_base64(hmac_result)

func test_sas_token_generation():
	"""SAS 토큰 생성 테스트"""
	debug_print("🧪 SAS 토큰 생성 테스트 중...")
	
	var test_token = generate_sas_token()
	if test_token != "" and test_token != "local_test_token":
		debug_print("✅ SAS 토큰 생성 테스트 성공")
		debug_print("토큰 길이: " + str(test_token.length()))
		
		if test_token.begins_with("SharedAccessSignature"):
			debug_print("✅ 토큰 형식 검증 통과")
		else:
			debug_print("❌ 토큰 형식 오류")
	else:
		debug_print("❌ SAS 토큰 생성 테스트 실패")

# =============================================================================
# HTTP 통신 및 텔레메트리
# =============================================================================

func _send_telemetry():
	"""텔레메트리 전송"""
	if local_test_mode or not telemetry_http or telemetry_in_progress:
		return
	
	var sas_token = generate_sas_token()
	if sas_token == "":
		return
	
	telemetry_in_progress = true
	
	var telemetry_data = get_telemetry_data()
	var url = "https://%s/devices/%s/messages/events?api-version=%s" % [iot_hub_hostname, device_id, api_version]
	var headers = [
		"Authorization: " + sas_token,
		"Content-Type: application/json",
		"Accept: application/json",
		"User-Agent: Godot-IoT-Device/1.0"
	]
	var json_data = JSON.stringify(telemetry_data)
	
	debug_print("📤 텔레메트리 전송 중...")
	var error = telemetry_http.request(url, headers, HTTPClient.METHOD_POST, json_data)
	
	if error != OK:
		debug_print("❌ 텔레메트리 HTTP 요청 실패: " + str(error))
		telemetry_in_progress = false

func get_telemetry_data() -> Dictionary:
	"""텔레메트리 데이터 생성"""
	if is_light_on:
		temperature += randf_range(0.1, 0.5)
	else:
		temperature -= randf_range(0.1, 0.3)
	temperature = clamp(temperature, 20.0, 35.0)
	
	return {
		"deviceId": device_id,
		"temperature": round(temperature * 10) / 10.0,
		"lightStatus": is_light_on,
		"brightness": brightness,
		"lightColor": {"r": light_color.r, "g": light_color.g, "b": light_color.b},
		"timestamp": Time.get_datetime_string_from_system(),
		"messageType": "telemetry",
		"communicationMethod": "http_only",
		"supportsDirectMethods": false,
		"note": "HTTP-only version - use telemetry for status updates"
	}

func _on_telemetry_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray):
	"""텔레메트리 응답 처리"""
	telemetry_in_progress = false
	debug_print("📤 텔레메트리 응답: " + str(response_code))
	
	if response_code in [200, 204]:
		debug_print("✅ 텔레메트리 전송 성공")
		is_connected_to_iot = true
		connection_retry_count = 0
	else:
		debug_print("❌ 텔레메트리 전송 실패: " + str(response_code))
		_handle_connection_error()

# =============================================================================
# Device Twin 관리
# =============================================================================

func _sync_device_twin():
	"""디바이스 트윈 동기화 및 온라인 상태 업데이트"""
	if local_test_mode:
		return
	
	debug_print("🔄 디바이스 트윈 동기화 중...")
	update_device_twin_status()

func update_device_twin_status():
	"""Device Twin을 통해 온라인 상태 업데이트"""
	if local_test_mode or twin_update_in_progress:
		return
	
	var sas_token = generate_sas_token()
	if sas_token == "":
		return
	
	debug_print("📡 Device Twin 상태 업데이트 중...")
	twin_update_in_progress = true
	
	# Device Twin 업데이트 데이터
	var twin_data = {
		"properties": {
			"reported": {
				"deviceOnline": true,
				"lastSeen": Time.get_datetime_string_from_system(),
				"supportsDirectMethods": false,
				"communicationMethod": "HTTP-only",
				"availableCommands": "Use telemetry monitoring for status updates",
				"deviceInfo": {
					"softwareVersion": "1.0.0-HTTP",
					"communicationProtocol": "HTTPS",
					"directMethodSupport": false,
					"telemetryOnly": true
				},
				"currentStatus": {
					"lightOn": is_light_on,
					"brightness": brightness,
					"color": {"r": light_color.r, "g": light_color.g, "b": light_color.b},
					"temperature": temperature
				}
			}
		}
	}
	
	var url = "https://%s/twins/%s?api-version=%s" % [iot_hub_hostname, device_id, api_version]
	var headers = [
		"Authorization: " + sas_token,
		"Content-Type: application/json",
		"Accept: application/json",
		"User-Agent: Godot-IoT-Device/1.0"
	]
	var json_data = JSON.stringify(twin_data)
	
	var error = twin_update_http.request(url, headers, HTTPClient.METHOD_PATCH, json_data)
	
	if error != OK:
		debug_print("❌ Device Twin 업데이트 실패: " + str(error))
		twin_update_in_progress = false

func _on_twin_update_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray):
	"""Device Twin 업데이트 응답 처리"""
	twin_update_in_progress = false
	debug_print("📡 Device Twin 업데이트 응답: " + str(response_code))
	
	if response_code == 200:
		debug_print("✅ Device Twin 업데이트 성공 - 디바이스 온라인 상태 알림")
		device_online_status = true
	else:
		debug_print("❌ Device Twin 업데이트 실패: " + str(response_code))
		var response_text = body.get_string_from_utf8()
		if response_text.length() > 0:
			debug_print("응답 내용: " + response_text.substr(0, 200))

# =============================================================================
# 전등 제어 함수들
# =============================================================================

func toggle_light():
	set_light_state(!is_light_on)

func set_light_state(state: bool):
	is_light_on = state
	update_light_visual()
	debug_print("💡 전등 " + ("켜짐" if is_light_on else "꺼짐"))
	
	if not local_test_mode and not telemetry_in_progress:
		# 상태 변경시 즉시 텔레메트리 전송
		call_deferred("_send_telemetry")
		# Device Twin도 업데이트
		call_deferred("update_device_twin_status")

func set_brightness(value: float):
	brightness = clamp(value, 0.0, 1.0)
	update_light_visual()
	debug_print("🔆 밝기 설정: " + str(int(brightness * 100)) + "%")
	
	if not local_test_mode:
		call_deferred("update_device_twin_status")

func set_color(color: Color):
	light_color = color
	update_light_visual()
	debug_print("🎨 색상 변경: " + str(color))
	
	if not local_test_mode:
		call_deferred("update_device_twin_status")

func update_light_visual():
	"""전등 시각적 효과 업데이트 (단일 정의)"""
	if not light_source or not light_bulb_mesh:
		return
	
	if is_light_on:
		light_source.visible = true
		light_source.light_energy = brightness * 2.0
		light_source.light_color = light_color
		
		if light_on_material:
			light_bulb_mesh.material_override = light_on_material
			light_on_material.emission = light_color
	else:
		light_source.visible = false
		if light_off_material:
			light_bulb_mesh.material_override = light_off_material

# =============================================================================
# 오류 처리 및 연결 관리
# =============================================================================

func _handle_connection_error():
	"""연결 오류 처리"""
	is_connected_to_iot = false
	connection_retry_count += 1
	
	if connection_retry_count >= max_retry_attempts:
		debug_print("❌ 최대 재시도 횟수 초과 ({}/{})".format([connection_retry_count, max_retry_attempts]))
		connection_retry_count = 0
	else:
		debug_print("⚠️ 연결 재시도 중... ({}/{})".format([connection_retry_count, max_retry_attempts]))

# =============================================================================
# 사용자 인터페이스
# =============================================================================

func _log_local_status():
	"""로컬 상태 로깅"""
	if is_light_on:
		temperature += randf_range(0.1, 0.3)
	else:
		temperature -= randf_range(0.05, 0.2)
	temperature = clamp(temperature, 22.0, 32.0)
	
	var status = get_device_status()
	debug_print("📊 로컬 상태: " + str(status))

func _input(event):
	"""키보드 입력 처리"""
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_SPACE:
				toggle_light()
			KEY_UP:
				set_brightness(brightness + 0.1)
			KEY_DOWN:
				set_brightness(brightness - 0.1)
			KEY_R:
				set_color(Color.RED)
			KEY_B:
				set_color(Color.BLUE)
			KEY_W:
				set_color(Color.WHITE)
			KEY_G:
				set_color(Color.GREEN)
			KEY_C:
				check_connection_status()
			KEY_M:
				toggle_test_mode()
			KEY_T:
				if local_test_mode:
					test_sas_token_generation()
				else:
					test_local_commands()
			KEY_S:
				if not local_test_mode:
					manual_telemetry_test()
			KEY_H:
				show_help()
			KEY_P:
				if not local_test_mode:
					print_device_status()
			KEY_O:
				if not local_test_mode:
					force_online_status()
			KEY_ENTER:
				simulate_command("turn_on")
			KEY_1:
				simulate_command("turn_on")
			KEY_2:
				simulate_command("turn_off")
			KEY_3:
				simulate_command("toggle")
			KEY_4:
				simulate_command("set_brightness_80")
			KEY_5:
				simulate_command("set_brightness_50")
			KEY_6:
				simulate_command("set_color_red")
			KEY_7:
				simulate_command("set_color_green")
			KEY_8:
				simulate_command("set_color_blue")
			KEY_9:
				force_online_status()
			KEY_0:
				debug_print("📊 현재 상태: " + str(get_device_status()))

func test_local_commands():
	"""로컬 명령 테스트"""
	debug_print("🧪 로컬 명령 테스트 시작...")
	
	var test_commands = ["turn_on", "set_brightness_50", "set_color_red", "turn_off"]
	
	for cmd in test_commands:
		debug_print("📞 테스트 명령: " + cmd)
		simulate_command(cmd)
		await get_tree().create_timer(1.0).timeout

func simulate_command(command: String):
	"""명령 시뮬레이션"""
	debug_print("🎭 명령 시뮬레이션: " + command)
	
	match command:
		"turn_on":
			set_light_state(true)
		"turn_off":
			set_light_state(false)
		"toggle":
			toggle_light()
		"set_brightness_50":
			set_brightness(0.5)
		"set_brightness_80":
			set_brightness(0.8)
		"set_color_red":
			set_color(Color.RED)
		"set_color_green":
			set_color(Color.GREEN)
		"set_color_blue":
			set_color(Color.BLUE)
		_:
			debug_print("❓ 알 수 없는 명령: " + command)

func force_online_status():
	"""강제로 온라인 상태 업데이트"""
	debug_print("🚀 강제 온라인 상태 업데이트...")
	update_device_twin_status()
	
	# 텔레메트리도 즉시 전송
	if not telemetry_in_progress:
		_send_telemetry()

func debug_print(message: String):
	"""디버그 출력"""
	if debug_mode:
		var timestamp = Time.get_datetime_string_from_system()
		print("[%s][%s][HTTP-Only] %s" % [timestamp, device_id, message])

func check_connection_status():
	"""연결 상태 확인"""
	debug_print("=== 🔍 연결 상태 진단 ===")
	debug_print("모드: " + ("로컬 테스트" if local_test_mode else "Azure IoT Hub (HTTP-Only)"))
	debug_print("Hostname: " + iot_hub_hostname)
	debug_print("Device ID: " + device_id)
	debug_print("SharedAccessKey 길이: " + str(shared_access_key.length()) + " characters")
	debug_print("IoT Hub 연결 상태: " + str(is_connected_to_iot))
	debug_print("재시도 횟수: " + str(connection_retry_count) + "/" + str(max_retry_attempts))
	
	if not local_test_mode:
		debug_print("\n=== 📊 HTTP 요청 상태 ===")
		debug_print("텔레메트리 진행 중: " + str(telemetry_in_progress))
		debug_print("Device Twin 업데이트 진행 중: " + str(twin_update_in_progress))
		
		debug_print("\n=== 🔌 Device Twin 상태 ===")
		debug_print("디바이스 온라인: " + str(device_online_status))
		debug_print("Direct Method 지원: false (HTTP-Only 버전)")
		debug_print("Device Twin 지원: true")
		
		debug_print("\n=== 🧪 SAS 토큰 테스트 ===")
		var test_token = generate_sas_token()
		if test_token != "":
			debug_print("✅ SAS 토큰 생성 성공")
			debug_print("토큰 시작: " + test_token.substr(0, min(50, test_token.length())) + "...")
		else:
			debug_print("❌ SAS 토큰 생성 실패")

func toggle_test_mode():
	"""테스트 모드 전환"""
	local_test_mode = !local_test_mode
	debug_print("🔄 모드 전환: " + ("로컬 테스트" if local_test_mode else "Azure IoT Hub (HTTP-Only)"))
	
	telemetry_in_progress = false
	twin_update_in_progress = false
	
	# 기존 타이머와 HTTP 노드 정리
	for child in get_children():
		if child is Timer or child is HTTPRequest:
			child.queue_free()
	
	await get_tree().process_frame
	
	if local_test_mode:
		setup_local_test_mode()
	else:
		setup_azure_http_mode()

func manual_telemetry_test():
	"""수동 텔레메트리 전송 테스트"""
	if local_test_mode:
		debug_print("⚠️ 로컬 테스트 모드에서는 텔레메트리 전송 불가")
		return
	
	if telemetry_in_progress:
		debug_print("⚠️ 텔레메트리 전송이 이미 진행 중입니다")
		return
	
	debug_print("🧪 수동 텔레메트리 전송 테스트 시작...")
	_send_telemetry()

func print_device_status():
	"""디바이스 상태 출력"""
	debug_print("=== 🔌 디바이스 상태 ===")
	debug_print("디바이스 온라인: " + str(device_online_status))
	debug_print("IoT Hub 연결: " + str(is_connected_to_iot))
	debug_print("Device Twin 지원: true")
	debug_print("Direct Method 지원: false (HTTP-Only)")
	debug_print("현재 전등 상태: " + ("켜짐" if is_light_on else "꺼짐"))
	debug_print("밝기: " + str(int(brightness * 100)) + "%")
	debug_print("색상: " + str(light_color))
	debug_print("온도: " + str(temperature) + "°C")

func show_help():
	"""도움말 출력"""
	debug_print("=== 🎮 키보드 조작법 (HTTP-Only 버전) ===")
	debug_print("스페이스: 전등 토글")
	debug_print("↑/↓: 밝기 조절")
	debug_print("R/G/B/W: 색상 변경 (빨강/초록/파랑/흰색)")
	debug_print("C: 연결 상태 확인")
	debug_print("M: 로컬/Azure 모드 전환")
	debug_print("T: " + ("SAS 토큰 테스트" if local_test_mode else "로컬 명령 테스트"))
	debug_print("S: " + ("해당 없음" if local_test_mode else "텔레메트리 전송"))
	debug_print("P: " + ("해당 없음" if local_test_mode else "디바이스 상태 확인"))
	debug_print("O: " + ("해당 없음" if local_test_mode else "강제 온라인 상태 업데이트"))
	debug_print("H: 이 도움말 표시")
	debug_print("Enter: 명령 시뮬레이션")
	debug_print("1-9: 다양한 명령 시뮬레이션")
	debug_print("0: 현재 상태 출력")
	debug_print("⚠️ 주의: 이 버전은 HTTP-Only이므로 Direct Method를 지원하지 않습니다")
	debug_print("💡 제어: Azure Portal에서 Device Twin을 통해 원하는 상태를 확인하거나")
	debug_print("    텔레메트리 데이터를 모니터링하여 상태 변화를 추적하세요")
	debug_print("===================")

# =============================================================================
# 추가 유틸리티 함수들
# =============================================================================

func get_device_status() -> Dictionary:
	"""현재 디바이스 상태 반환"""
	return {
		"deviceId": device_id,
		"lightStatus": is_light_on,
		"brightness": brightness,
		"color": {
			"r": light_color.r,
			"g": light_color.g,
			"b": light_color.b
		},
		"temperature": round(temperature * 10) / 10.0,
		"connectionStatus": is_connected_to_iot,
		"mode": "local" if local_test_mode else "azure_http_only",
		"communicationMethod": "http_only",
		"serverStatus": {
			"deviceOnline": device_online_status,
			"twinSupported": true,
			"directMethodSupported": false,
			"httpOnly": true
		},
		"httpStatus": {
			"telemetry_busy": telemetry_in_progress,
			"twin_update_busy": twin_update_in_progress
		},
		"timestamp": Time.get_datetime_string_from_system()
	}

func _notification(what):
	"""알림 처리"""
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		debug_print("🛑 Smart Light HTTP-Only 종료 중...")
		
		if telemetry_http:
			telemetry_http.cancel_request()
		if twin_update_http:
			twin_update_http.cancel_request()
		
		get_tree().quit()
	elif what == NOTIFICATION_READY:
		await get_tree().create_timer(1.0).timeout
		if debug_mode:
			show_help()

# =============================================================================
# 성능 모니터링 및 최적화
# =============================================================================

func ready_monitor_performance():
	"""성능 모니터링 설정"""
	if debug_mode:
		var performance_timer = Timer.new()
		performance_timer.wait_time = 60.0
		performance_timer.autostart = true
		performance_timer.timeout.connect(log_performance_stats)
		add_child(performance_timer)

func log_performance_stats():
	"""성능 통계 로깅"""
	if not debug_mode:
		return
	
	debug_print("=== 📈 성능 통계 (HTTP-Only) ===")
	debug_print("FPS: " + str(Engine.get_frames_per_second()))
	debug_print("메모리 사용량: " + str(OS.get_static_memory_usage()) + " bytes")
	debug_print("활성 HTTP 요청 수: " + str(int(telemetry_in_progress) + int(twin_update_in_progress)))
	debug_print("디바이스 온라인 상태: " + str(device_online_status))

func ready_auto_reconnect():
	"""자동 재연결 시스템 설정"""
	if not local_test_mode:
		var reconnect_timer = Timer.new()
		reconnect_timer.wait_time = 300.0
		reconnect_timer.autostart = true
		reconnect_timer.timeout.connect(check_and_reconnect)
		add_child(reconnect_timer)

func check_and_reconnect():
	"""연결 상태 확인 및 자동 재연결"""
	if local_test_mode:
		return
	
	if not is_connected_to_iot and connection_retry_count == 0:
		debug_print("🔄 자동 재연결 시도...")
		_send_telemetry()
	
	# Device Twin 상태 정기 업데이트
	if not device_online_status:
		debug_print("🔌 디바이스 온라인 상태 업데이트...")
		update_device_twin_status()
