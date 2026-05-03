extends Node3D
class_name SmartLight

# Smart Light Controller with Fixed HTTP Request Management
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

# HTTP 요청 노드들 (분리)
var telemetry_http: HTTPRequest
var c2d_http: HTTPRequest
var ack_http: HTTPRequest

# 전등 상태
var is_light_on: bool = false
var brightness: float = 1.0
var light_color: Color = Color.WHITE
var temperature: float = 25.0

# Azure IoT Hub 통신 관련
var iot_hub_hostname: String
var shared_access_key: String = ""
var api_version: String = "2020-03-13"

# C2D 메시지 수신 관련
var c2d_polling_timer: Timer
var last_message_id: String = ""
var message_polling_interval: float = 7.0

# 연결 상태 관리
var is_connected_to_iot: bool = false
var connection_retry_count: int = 0
var max_retry_attempts: int = 3

# HTTP 요청 상태 관리
var telemetry_in_progress: bool = false
var c2d_in_progress: bool = false
var ack_in_progress: bool = false

# 타이머들
var telemetry_timer: Timer
var twin_sync_timer: Timer

# 머티리얼
var light_on_material: StandardMaterial3D
var light_off_material: StandardMaterial3D

# 대기열 시스템
var pending_telemetry: Array = []
var pending_c2d_acks: Array = []

func _ready():
	debug_print("=== Smart Light 초기화 시작 ===")
	debug_print("모드: " + ("로컬 테스트" if local_test_mode else "Azure IoT 연결"))
	
	setup_light_materials()
	
	if local_test_mode:
		setup_local_test_mode()
	else:
		setup_azure_mode()
	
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

func setup_azure_mode():
	"""Azure IoT 모드 설정"""
	debug_print("☁️ Azure IoT Hub 모드로 설정됨")
	
	if not parse_connection_string():
		debug_print("❌ 연결 문자열 파싱 실패")
		return
	
	test_sas_token_generation()
	create_http_request_nodes()
	setup_timers()
	setup_c2d_message_polling()
	ready_monitor_performance()
	ready_auto_reconnect()
	show_help()

func create_http_request_nodes():
	"""분리된 HTTP 요청 노드들 생성"""
	debug_print("🌐 HTTP 요청 노드들 생성 중...")
	
	telemetry_http = HTTPRequest.new()
	telemetry_http.name = "TelemetryHTTP"
	telemetry_http.timeout = 15.0
	telemetry_http.request_completed.connect(_on_telemetry_completed)
	add_child(telemetry_http)
	
	c2d_http = HTTPRequest.new()
	c2d_http.name = "C2DHTTP"
	c2d_http.timeout = 10.0
	c2d_http.request_completed.connect(_on_c2d_request_completed)
	add_child(c2d_http)
	
	ack_http = HTTPRequest.new()
	ack_http.name = "AckHTTP"
	ack_http.timeout = 8.0
	ack_http.request_completed.connect(_on_ack_completed)
	add_child(ack_http)
	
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

func setup_c2d_message_polling():
	"""C2D 메시지 폴링 설정"""
	if local_test_mode:
		return
	
	c2d_polling_timer = Timer.new()
	c2d_polling_timer.wait_time = message_polling_interval
	c2d_polling_timer.autostart = true
	c2d_polling_timer.timeout.connect(_check_c2d_messages)
	add_child(c2d_polling_timer)
	
	debug_print("📨 C2D 폴링 설정 완료 ({}초 간격)".format([message_polling_interval]))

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
	telemetry_timer.wait_time = 35.0
	telemetry_timer.autostart = true
	telemetry_timer.timeout.connect(_send_telemetry)
	add_child(telemetry_timer)
	
	twin_sync_timer = Timer.new()
	twin_sync_timer.wait_time = 120.0
	twin_sync_timer.autostart = true
	twin_sync_timer.timeout.connect(_sync_device_twin)
	add_child(twin_sync_timer)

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
# C2D 메시지 처리 (강화된 디버깅)
# =============================================================================

func _check_c2d_messages():
	"""C2D 메시지 확인"""
	if local_test_mode or not c2d_http or c2d_in_progress:
		if c2d_in_progress:
			debug_print("⏳ C2D 요청 진행 중, 건너뜀")
		return
	
	var sas_token = generate_sas_token()
	if sas_token == "":
		debug_print("❌ SAS 토큰 생성 실패 - C2D 확인 중단")
		return
	
	c2d_in_progress = true
	
	var url = "https://%s/devices/%s/messages/devicebound?api-version=%s" % [iot_hub_hostname, device_id, api_version]
	var headers = [
		"Authorization: " + sas_token,
		"Content-Type: application/json",
		"Accept: application/json",
		"User-Agent: Godot-IoT-Device/1.0"
	]
	
	debug_print("📨 C2D 메시지 확인 중...")
	var error = c2d_http.request(url, headers, HTTPClient.METHOD_GET)
	
	if error != OK:
		debug_print("❌ C2D HTTP 요청 실패: " + str(error))
		c2d_in_progress = false
		_handle_connection_error()

func _on_c2d_request_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray):
	"""C2D 응답 처리"""
	c2d_in_progress = false
	
	var response_text = body.get_string_from_utf8()
	debug_print("📥 === C2D 응답 상세 정보 ===")
	debug_print("  - 결과 코드: " + str(result))
	debug_print("  - HTTP 상태: " + str(response_code))
	debug_print("  - 응답 길이: " + str(response_text.length()))
	debug_print("  - 현재 시간: " + Time.get_datetime_string_from_system())
	
	if headers.size() > 0:
		debug_print("  - 응답 헤더들:")
		for i in range(min(headers.size(), 5)):
			debug_print("    [" + str(i) + "] " + headers[i])
		if headers.size() > 5:
			debug_print("    ... (+" + str(headers.size() - 5) + "개 더)")
	else:
		debug_print("  - 응답 헤더 없음")
	
	if response_text.length() > 0:
		var preview = response_text.substr(0, min(200, response_text.length()))
		debug_print("  - 응답 내용: '" + preview + "'")
		if response_text.length() > 200:
			debug_print("    ... (총 " + str(response_text.length()) + "자)")
	
	match response_code:
		200:
			if response_text.length() > 0:
				debug_print("🎉 === 새 C2D 메시지 발견! ===")
				process_c2d_message_enhanced(response_text, headers)
				is_connected_to_iot = true
				connection_retry_count = 0
			else:
				debug_print("⚠️ HTTP 200이지만 메시지 내용이 비어있음")
		204:
			debug_print("📭 새 메시지 없음")
			is_connected_to_iot = true
			connection_retry_count = 0
		401:
			debug_print("❌ C2D 인증 실패 (401)")
			_handle_connection_error()
		404:
			debug_print("❌ C2D 디바이스 없음 (404)")
			_handle_connection_error()
		0:
			debug_print("❌ C2D 연결 실패 (네트워크 오류)")
			_handle_connection_error()
		_:
			debug_print("❌ C2D 예상치 못한 응답: " + str(response_code))
			_handle_connection_error()

func process_c2d_message_enhanced(message_text: String, headers: PackedStringArray):
	"""C2D 메시지 처리"""
	debug_print("🔍 === C2D 메시지 분석 시작 ===")
	
	var message_id = ""
	var etag = ""
	
	for header in headers:
		var header_lower = header.to_lower()
		if header_lower.begins_with("iothub-messageid:"):
			var parts = header.split(": ")
			if parts.size() > 1:
				message_id = parts[1].strip_edges()
		elif header_lower.begins_with("etag:"):
			var parts = header.split(": ")
			if parts.size() > 1:
				etag = parts[1].strip_edges()
	
	debug_print("이전 메시지 ID: '" + last_message_id + "'")
	debug_print("현재 메시지 ID: '" + message_id + "'")
	
	if message_id == "":
		debug_print("⚠️ 메시지 ID가 없음, 타임스탬프로 생성")
		message_id = "msg_" + str(Time.get_unix_time_from_system())
	
	if message_id == last_message_id:
		debug_print("⚠️ 중복 메시지이지만 처리 진행")
	
	last_message_id = message_id
	
	debug_print("🔍 메시지 내용 분석...")
	var preview = message_text.substr(0, min(100, message_text.length()))
	debug_print("메시지 미리보기: '" + preview + "'")
	
	var json = JSON.new()
	var parse_result = json.parse(message_text)
	
	if parse_result == OK:
		var message_data = json.data
		debug_print("✅ JSON 파싱 성공!")
		debug_print("파싱된 데이터: " + str(message_data))
		
		if message_data.has("command"):
			debug_print("📋 구조화된 명령: " + str(message_data.command))
			execute_iot_command(message_data.command, message_data.get("parameters", {}))
		else:
			debug_print("⚠️ command 필드 없음, 단순 명령으로 처리")
			process_simple_command_enhanced(message_text)
	else:
		debug_print("❌ JSON 파싱 실패, 단순 텍스트로 처리")
		process_simple_command_enhanced(message_text)
	
	acknowledge_c2d_message(message_id, etag)

func process_simple_command_enhanced(command_text: String):
	"""단순 텍스트 명령 처리"""
	var original_command = command_text.strip_edges()
	var command = original_command.to_lower()
	
	debug_print("🎤 === 음성 명령 실행 ===")
	debug_print("원본: '" + original_command + "'")
	debug_print("변환: '" + command + "'")
	
	var command_executed = false
	
	if command.contains("turn_on") or command.contains("on") or command.contains("켜") or command == "1":
		debug_print("💡 전등 켜기 명령 인식")
		set_light_state(true)
		command_executed = true
	elif command.contains("turn_off") or command.contains("off") or command.contains("꺼") or command == "0":
		debug_print("💡 전등 끄기 명령 인식")
		set_light_state(false)
		command_executed = true
	elif command.contains("toggle") or command.contains("토글"):
		debug_print("💡 전등 토글 명령 인식")
		toggle_light()
		command_executed = true
	else:
		debug_print("❓ 알 수 없는 명령: '" + command + "'")
		debug_print("🔄 기본 동작으로 전등 켜기 실행")
		set_light_state(true)
		command_executed = true
	
	if command_executed:
		debug_print("✅ 명령 실행 완료!")
	else:
		debug_print("❌ 명령 실행 실패!")

func force_check_c2d():
	"""강제 C2D 메시지 확인"""
	debug_print("🚀 강제 C2D 메시지 확인...")
	if c2d_in_progress:
		debug_print("진행 중인 요청 취소")
		if c2d_http:
			c2d_http.cancel_request()
		c2d_in_progress = false
	
	_check_c2d_messages()

func set_fast_polling():
	"""빠른 폴링 모드"""
	if c2d_polling_timer:
		c2d_polling_timer.wait_time = 2.0
		debug_print("⚡ C2D 폴링 간격을 2초로 변경")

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
		"messageType": "telemetry"
	}

func acknowledge_c2d_message(message_id: String, etag: String):
	"""메시지 확인 응답"""
	if local_test_mode or message_id == "" or not ack_http or ack_in_progress:
		return
	
	var sas_token = generate_sas_token()
	if sas_token == "":
		return
	
	ack_in_progress = true
	
	var url = "https://%s/devices/%s/messages/devicebound/%s?api-version=%s" % [iot_hub_hostname, device_id, message_id, api_version]
	var headers = [
		"Authorization: " + sas_token,
		"User-Agent: Godot-IoT-Device/1.0"
	]
	
	if etag != "":
		headers.append("If-Match: " + etag)
	
	debug_print("✅ 메시지 확인 응답 전송: " + message_id)
	var error = ack_http.request(url, headers, HTTPClient.METHOD_DELETE)
	
	if error != OK:
		debug_print("❌ 메시지 확인 요청 실패: " + str(error))
		ack_in_progress = false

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

func _on_ack_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray):
	"""메시지 확인 응답 처리"""
	ack_in_progress = false
	debug_print("✅ 메시지 확인 응답: " + str(response_code))

# =============================================================================
# 전등 제어 함수들
# =============================================================================

func execute_iot_command(command: String, parameters: Dictionary):
	"""IoT 명령 실행"""
	debug_print("⚡ 구조화된 명령 실행: " + command + " " + str(parameters))
	
	match command:
		"turn_on":
			set_light_state(true)
		"turn_off":
			set_light_state(false)
		"toggle_light":
			toggle_light()
		"set_brightness":
			if parameters.has("value"):
				set_brightness(parameters.value)
		"set_color":
			if parameters.has("color"):
				var color_data = parameters.color
				set_color(Color(color_data.r, color_data.g, color_data.b))
		"get_status":
			_send_telemetry()
		_:
			debug_print("❓ 알 수 없는 구조화된 명령: " + command)

func toggle_light():
	set_light_state(!is_light_on)

func set_light_state(state: bool):
	is_light_on = state
	update_light_visual()
	debug_print("💡 전등 " + ("켜짐" if is_light_on else "꺼짐"))
	
	if not local_test_mode and not telemetry_in_progress:
		_send_telemetry()

func set_brightness(value: float):
	brightness = clamp(value, 0.0, 1.0)
	update_light_visual()
	debug_print("🔆 밝기 설정: " + str(int(brightness * 100)) + "%")

func set_color(color: Color):
	light_color = color
	update_light_visual()
	debug_print("🎨 색상 변경: " + str(color))

func update_light_visual():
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

func _sync_device_twin():
	"""디바이스 트윈 동기화"""
	if local_test_mode:
		return
	debug_print("🔄 디바이스 트윈 동기화 중...")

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
			KEY_C:
				check_connection_status()
			KEY_M:
				toggle_test_mode()
			KEY_T:
				if local_test_mode:
					test_sas_token_generation()
				else:
					force_check_c2d()
			KEY_S:
				if not local_test_mode:
					manual_telemetry_test()
			KEY_H:
				show_help()
			KEY_Q:
				show_queue_status()
			KEY_F:
				if not local_test_mode:
					set_fast_polling()
			KEY_ENTER:
				process_simple_command_enhanced("turn_on")

func debug_print(message: String):
	"""디버그 출력"""
	if debug_mode:
		var timestamp = Time.get_datetime_string_from_system()
		print("[%s][%s] %s" % [timestamp, device_id, message])

func check_connection_status():
	"""연결 상태 확인"""
	debug_print("=== 🔍 연결 상태 진단 ===")
	debug_print("모드: " + ("로컬 테스트" if local_test_mode else "Azure IoT Hub"))
	debug_print("Hostname: " + iot_hub_hostname)
	debug_print("Device ID: " + device_id)
	debug_print("SharedAccessKey 길이: " + str(shared_access_key.length()) + " characters")
	debug_print("IoT Hub 연결 상태: " + str(is_connected_to_iot))
	debug_print("재시도 횟수: " + str(connection_retry_count) + "/" + str(max_retry_attempts))
	
	if not local_test_mode:
		debug_print("\n=== 📊 HTTP 요청 상태 ===")
		debug_print("텔레메트리 진행 중: " + str(telemetry_in_progress))
		debug_print("C2D 진행 중: " + str(c2d_in_progress))
		debug_print("ACK 진행 중: " + str(ack_in_progress))
		
		debug_print("\n=== 🧪 SAS 토큰 테스트 ===")
		var test_token = generate_sas_token()
		if test_token != "":
			debug_print("✅ SAS 토큰 생성 성공")
			debug_print("토큰 시작: " + test_token.substr(0, min(50, test_token.length())) + "...")
		else:
			debug_print("❌ SAS 토큰 생성 실패")

func show_queue_status():
	"""대기열 상태 표시"""
	debug_print("=== 📋 대기열 상태 ===")
	debug_print("텔레메트리 진행 중: " + str(telemetry_in_progress))
	debug_print("C2D 진행 중: " + str(c2d_in_progress))
	debug_print("ACK 진행 중: " + str(ack_in_progress))

func toggle_test_mode():
	"""테스트 모드 전환"""
	local_test_mode = !local_test_mode
	debug_print("🔄 모드 전환: " + ("로컬 테스트" if local_test_mode else "Azure IoT Hub"))
	
	telemetry_in_progress = false
	c2d_in_progress = false
	ack_in_progress = false
	pending_telemetry.clear()
	pending_c2d_acks.clear()
	
	for child in get_children():
		if child is Timer or child is HTTPRequest:
			child.queue_free()
	
	await get_tree().process_frame
	
	if local_test_mode:
		setup_local_test_mode()
	else:
		setup_azure_mode()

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

func show_help():
	"""도움말 출력"""
	debug_print("=== 🎮 키보드 조작법 ===")
	debug_print("스페이스: 전등 토글")
	debug_print("↑/↓: 밝기 조절")
	debug_print("R/G/B/W: 색상 변경 (빨강/초록/파랑/흰색)")
	debug_print("C: 연결 상태 확인")
	debug_print("M: 로컬/Azure 모드 전환")
	debug_print("T: " + ("SAS 토큰 테스트" if local_test_mode else "강제 C2D 메시지 확인"))
	debug_print("S: " + ("해당 없음" if local_test_mode else "텔레메트리 전송"))
	debug_print("F: " + ("해당 없음" if local_test_mode else "빠른 폴링 모드 (2초)"))
	debug_print("Q: 대기열 상태 확인")
	debug_print("H: 이 도움말 표시")
	debug_print("Enter: 직접 turn_on 명령 테스트")
	debug_print("1-5: 음성 명령 시뮬레이션")
	debug_print("0: 현재 상태 출력")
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
		"mode": "local" if local_test_mode else "azure",
		"httpStatus": {
			"telemetry_busy": telemetry_in_progress,
			"c2d_busy": c2d_in_progress,
			"ack_busy": ack_in_progress
		},
		"timestamp": Time.get_datetime_string_from_system()
	}

func simulate_voice_command(command: String):
	"""음성 명령 시뮬레이션 (테스트용)"""
	debug_print("🎤 음성 명령 시뮬레이션: '" + command + "'")
	process_simple_command_enhanced(command)

func _unhandled_key_input(event):
	"""추가 키 입력 처리"""
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_1:
				simulate_voice_command("turn_on")
			KEY_2:
				simulate_voice_command("turn_off")
			KEY_3:
				simulate_voice_command("toggle")
			KEY_4:
				simulate_voice_command("bright")
			KEY_5:
				simulate_voice_command("dim")
			KEY_6:
				simulate_voice_command("red")
			KEY_7:
				simulate_voice_command("green")
			KEY_8:
				simulate_voice_command("blue")
			KEY_9:
				simulate_voice_command("white")
			KEY_0:
				debug_print("📊 현재 상태: " + str(get_device_status()))

func _notification(what):
	"""알림 처리"""
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		debug_print("🛑 Smart Light 종료 중...")
		
		if telemetry_http:
			telemetry_http.cancel_request()
		if c2d_http:
			c2d_http.cancel_request()
		if ack_http:
			ack_http.cancel_request()
		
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
	
	debug_print("=== 📈 성능 통계 ===")
	debug_print("FPS: " + str(Engine.get_frames_per_second()))
	debug_print("메모리 사용량: " + str(OS.get_static_memory_usage()) + " bytes")
	debug_print("활성 HTTP 요청 수: " + str(int(telemetry_in_progress) + int(c2d_in_progress) + int(ack_in_progress)))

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

