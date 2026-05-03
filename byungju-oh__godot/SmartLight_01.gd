extends Node3D
class_name SmartLightMQTT

# Smart Light Controller with MQTT Communication
# 테스트/배포 모드 설정
@export_group("연결 모드")
@export var local_test_mode: bool = false
@export var debug_mode: bool = true

# Azure IoT Hub MQTT 연결 정보
@export_group("Azure IoT MQTT 설정")
@export var device_id: String = "smart_light_01"
@export var mqtt_port: int = 8883  # Azure IoT Hub MQTT over SSL
@export var mqtt_keep_alive: int = 300  # 5분

# 전등 관련 노드들
@onready var light_bulb_mesh: MeshInstance3D = $LightBulbMesh
@onready var light_source: OmniLight3D = $OmniLight3D

# MQTT 클라이언트
var mqtt_client: MQTTClient
var tls_options: TLSOptions

# 전등 상태
var is_light_on: bool = false
var brightness: float = 1.0
var light_color: Color = Color.WHITE
var temperature: float = 25.0

# Azure IoT Hub 통신 관련
var iot_hub_hostname: String
var shared_access_key: String = ""
var mqtt_username: String
var mqtt_password: String

# MQTT 토픽들
var telemetry_topic: String
var c2d_topic: String
var device_twin_desired_topic: String
var device_twin_reported_topic: String
var direct_method_topic: String

# 연결 상태 관리
var is_connected_to_mqtt: bool = false
var connection_retry_count: int = 0
var max_retry_attempts: int = 3
var reconnect_timer: Timer

# 타이머들
var telemetry_timer: Timer
var twin_sync_timer: Timer
var heartbeat_timer: Timer

# 머티리얼
var light_on_material: StandardMaterial3D
var light_off_material: StandardMaterial3D

# 메시지 대기열
var pending_messages: Array = []
var message_queue_max_size: int = 100

func _ready():
	debug_print("=== Smart Light MQTT 초기화 시작 ===")
	debug_print("모드: " + ("로컬 테스트" if local_test_mode else "Azure IoT MQTT 연결"))
	
	setup_light_materials()
	
	if local_test_mode:
		setup_local_test_mode()
	else:
		setup_mqtt_mode()
	
	debug_print("=== Smart Light MQTT 초기화 완료 ===")

func setup_local_test_mode():
	"""로컬 테스트 모드 설정"""
	debug_print("🏠 로컬 테스트 모드로 설정됨")
	show_help()
	
	var local_timer = Timer.new()
	local_timer.wait_time = 5.0
	local_timer.autostart = true
	local_timer.timeout.connect(_log_local_status)
	add_child(local_timer)

func setup_mqtt_mode():
	"""MQTT 모드 설정"""
	debug_print("📡 Azure IoT Hub MQTT 모드로 설정됨")
	
	if not parse_connection_string():
		debug_print("❌ 연결 문자열 파싱 실패")
		return
	
	setup_mqtt_topics()
	setup_mqtt_client()
	setup_timers()
	setup_reconnect_timer()
	connect_to_mqtt()
	show_help()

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

func setup_mqtt_topics():
	"""MQTT 토픽 설정"""
	debug_print("📋 MQTT 토픽 설정 중...")
	
	# Azure IoT Hub MQTT 토픽 구조
	telemetry_topic = "devices/" + device_id + "/messages/events/"
	c2d_topic = "devices/" + device_id + "/messages/devicebound/#"
	device_twin_desired_topic = "$iothub/twin/PATCH/properties/desired/#"
	device_twin_reported_topic = "$iothub/twin/PATCH/properties/reported/?$rid="
	direct_method_topic = "$iothub/methods/POST/#"
	
	# MQTT 인증 정보 설정
	mqtt_username = iot_hub_hostname + "/" + device_id + "/?api-version=2021-04-12"
	mqtt_password = generate_sas_token()
	
	debug_print("✅ MQTT 토픽 설정 완료")
	debug_print("📤 텔레메트리: " + telemetry_topic)
	debug_print("📥 C2D: " + c2d_topic)

func setup_mqtt_client():
	"""MQTT 클라이언트 설정"""
	debug_print("🔌 MQTT 클라이언트 설정 중...")
	
	mqtt_client = MQTTClient.new()
	add_child(mqtt_client)
	
	# SSL/TLS 설정
	tls_options = TLSOptions.client()
	
	# MQTT 이벤트 연결
	mqtt_client.broker_connected.connect(_on_mqtt_connected)
	mqtt_client.broker_disconnected.connect(_on_mqtt_disconnected)
	mqtt_client.broker_connection_failed.connect(_on_mqtt_connection_failed)
	mqtt_client.received_message.connect(_on_mqtt_message_received)
	
	debug_print("✅ MQTT 클라이언트 설정 완료")

func connect_to_mqtt():
	"""MQTT 브로커에 연결"""
	if local_test_mode or not mqtt_client:
		return
	
	debug_print("🔗 MQTT 브로커 연결 시도...")
	debug_print("서버: " + iot_hub_hostname + ":" + str(mqtt_port))
	debug_print("사용자명: " + mqtt_username)
	debug_print("클라이언트 ID: " + device_id)
	
	# 새 SAS 토큰 생성
	mqtt_password = generate_sas_token()
	if mqtt_password == "":
		debug_print("❌ SAS 토큰 생성 실패")
		return
	
	var error = mqtt_client.connect_to_broker(
		iot_hub_hostname,
		mqtt_port,
		mqtt_username,
		mqtt_password,
		device_id,
		mqtt_keep_alive,
		true,  # clean_session
		tls_options
	)
	
	if error != OK:
		debug_print("❌ MQTT 연결 시도 실패: " + str(error))
		_handle_connection_error()

func _on_mqtt_connected():
	"""MQTT 연결 성공"""
	debug_print("✅ MQTT 브로커 연결 성공!")
	is_connected_to_mqtt = true
	connection_retry_count = 0
	
	# 구독 설정
	subscribe_to_topics()
	
	# 초기 디바이스 트윈 요청
	request_device_twin()
	
	# 대기열에 있는 메시지 전송
	process_message_queue()

func _on_mqtt_disconnected():
	"""MQTT 연결 해제"""
	debug_print("❌ MQTT 브로커 연결 해제됨")
	is_connected_to_mqtt = false
	_handle_connection_error()

func _on_mqtt_connection_failed():
	"""MQTT 연결 실패"""
	debug_print("❌ MQTT 브로커 연결 실패")
	is_connected_to_mqtt = false
	_handle_connection_error()

func subscribe_to_topics():
	"""필요한 토픽들에 구독"""
	if not mqtt_client or not is_connected_to_mqtt:
		return
	
	debug_print("📋 토픽 구독 중...")
	
	# C2D 메시지 구독
	mqtt_client.subscribe(c2d_topic, 1)
	debug_print("📥 C2D 토픽 구독: " + c2d_topic)
	
	# 디바이스 트윈 desired 속성 구독
	mqtt_client.subscribe(device_twin_desired_topic, 1)
	debug_print("👥 디바이스 트윈 desired 구독: " + device_twin_desired_topic)
	
	# 직접 메서드 구독
	mqtt_client.subscribe(direct_method_topic, 1)
	debug_print("🎯 직접 메서드 구독: " + direct_method_topic)

func _on_mqtt_message_received(topic: String, message: String):
	"""MQTT 메시지 수신 처리"""
	debug_print("📨 === MQTT 메시지 수신 ===")
	debug_print("토픽: " + topic)
	debug_print("메시지 길이: " + str(message.length()))
	
	var preview = message.substr(0, min(200, message.length()))
	debug_print("메시지 미리보기: " + preview)
	
	# 토픽에 따른 메시지 처리
	if topic.begins_with("devices/" + device_id + "/messages/devicebound/"):
		process_c2d_message(message, topic)
	elif topic.begins_with("$iothub/twin/PATCH/properties/desired/"):
		process_twin_desired_update(message)
	elif topic.begins_with("$iothub/methods/POST/"):
		process_direct_method(message, topic)
	else:
		debug_print("❓ 알 수 없는 토픽: " + topic)

func process_c2d_message(message: String, topic: String):
	"""C2D 메시지 처리"""
	debug_print("🎯 === C2D 메시지 처리 ===")
	
	var json = JSON.new()
	var parse_result = json.parse(message)
	
	if parse_result == OK:
		var message_data = json.data
		debug_print("✅ JSON 파싱 성공!")
		debug_print("데이터: " + str(message_data))
		
		if message_data.has("command"):
			execute_iot_command(message_data.command, message_data.get("parameters", {}))
		else:
			process_simple_command(message)
	else:
		debug_print("⚠️ JSON 파싱 실패, 단순 텍스트로 처리")
		process_simple_command(message)

func process_twin_desired_update(message: String):
	"""디바이스 트윈 desired 속성 업데이트 처리"""
	debug_print("👥 === 디바이스 트윈 업데이트 ===")
	
	var json = JSON.new()
	var parse_result = json.parse(message)
	
	if parse_result == OK:
		var desired_properties = json.data
		debug_print("✅ Desired 속성: " + str(desired_properties))
		
		# 원하는 속성에 따라 디바이스 상태 업데이트
		if desired_properties.has("lightStatus"):
			set_light_state(desired_properties.lightStatus)
		
		if desired_properties.has("brightness"):
			set_brightness(desired_properties.brightness)
		
		if desired_properties.has("lightColor"):
			var color_data = desired_properties.lightColor
			set_color(Color(color_data.r, color_data.g, color_data.b))
		
		# 보고된 속성 업데이트
		report_device_state()

func process_direct_method(message: String, topic: String):
	"""직접 메서드 처리"""
	debug_print("🎯 === 직접 메서드 호출 ===")
	
	# 토픽에서 메서드 이름과 요청 ID 추출
	var topic_parts = topic.split("/")
	var method_name = ""
	var request_id = ""
	
	for i in range(topic_parts.size()):
		if topic_parts[i] == "POST" and i + 1 < topic_parts.size():
			method_name = topic_parts[i + 1]
		elif topic_parts[i].begins_with("?$rid="):
			request_id = topic_parts[i].substr(6)
	
	debug_print("메서드 이름: " + method_name)
	debug_print("요청 ID: " + request_id)
	
	var response_data = {}
	var status_code = 200
	
	match method_name:
		"turn_on":
			set_light_state(true)
			response_data = {"result": "light turned on", "status": is_light_on}
		"turn_off":
			set_light_state(false)
			response_data = {"result": "light turned off", "status": is_light_on}
		"toggle_light":
			toggle_light()
			response_data = {"result": "light toggled", "status": is_light_on}
		"get_status":
			response_data = get_device_status()
		"set_brightness":
			var json = JSON.new()
			if json.parse(message) == OK and json.data.has("brightness"):
				set_brightness(json.data.brightness)
				response_data = {"result": "brightness set", "brightness": brightness}
			else:
				status_code = 400
				response_data = {"error": "invalid brightness parameter"}
		_:
			status_code = 404
			response_data = {"error": "method not found"}
	
	# 직접 메서드 응답 전송
	send_direct_method_response(method_name, request_id, status_code, response_data)

func send_direct_method_response(method_name: String, request_id: String, status_code: int, response_data: Dictionary):
	"""직접 메서드 응답 전송"""
	if not mqtt_client or not is_connected_to_mqtt or request_id == "":
		return
	
	var response_topic = "$iothub/methods/res/" + str(status_code) + "/?$rid=" + request_id
	var response_message = JSON.stringify(response_data)
	
	debug_print("📤 직접 메서드 응답 전송")
	debug_print("토픽: " + response_topic)
	debug_print("응답: " + response_message)
	
	mqtt_client.publish(response_topic, response_message, 1)

func process_simple_command(command_text: String):
	"""단순 텍스트 명령 처리"""
	var original_command = command_text.strip_edges()
	var command = original_command.to_lower()
	
	debug_print("🎤 === 음성 명령 실행 ===")
	debug_print("원본: '" + original_command + "'")
	debug_print("변환: '" + command + "'")
	
	if command.contains("turn_on") or command.contains("on") or command.contains("켜") or command == "1":
		set_light_state(true)
	elif command.contains("turn_off") or command.contains("off") or command.contains("꺼") or command == "0":
		set_light_state(false)
	elif command.contains("toggle") or command.contains("토글"):
		toggle_light()
	else:
		debug_print("❓ 알 수 없는 명령, 기본적으로 전등 켜기")
		set_light_state(true)

# =============================================================================
# SAS 토큰 생성 (HMAC-SHA256)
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
	var expiry = Time.get_unix_time_from_system() + 3600  # 1시간 후 만료
	
	var string_to_sign = encoded_resource_uri + "\n" + str(int(expiry))
	var signature = generate_hmac_sha256(string_to_sign, shared_access_key)
	
	if signature == "":
		debug_print("❌ 서명 생성 실패")
		return ""
	
	var encoded_signature = signature.uri_encode()
	var sas_token = "SharedAccessSignature sr=%s&sig=%s&se=%d" % [encoded_resource_uri, encoded_signature, int(expiry)]
	
	return sas_token

func generate_hmac_sha256(message: String, key: String) -> String:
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

# =============================================================================
# 텔레메트리 및 디바이스 트윈
# =============================================================================

func _send_telemetry():
	"""텔레메트리 전송"""
	if local_test_mode:
		return
	
	var telemetry_data = get_telemetry_data()
	var message = JSON.stringify(telemetry_data)
	
	if is_connected_to_mqtt and mqtt_client:
		debug_print("📤 텔레메트리 전송: " + telemetry_topic)
		mqtt_client.publish(telemetry_topic, message, 1)
	else:
		# 연결이 안 되어 있으면 대기열에 추가
		add_to_message_queue("telemetry", message)

func get_telemetry_data() -> Dictionary:
	"""텔레메트리 데이터 생성"""
	# 온도 시뮬레이션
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

func report_device_state():
	"""디바이스 상태를 reported 속성으로 보고"""
	if not is_connected_to_mqtt or not mqtt_client:
		return
	
	var reported_properties = {
		"lightStatus": is_light_on,
		"brightness": brightness,
		"lightColor": {"r": light_color.r, "g": light_color.g, "b": light_color.b},
		"temperature": round(temperature * 10) / 10.0,
		"lastUpdate": Time.get_datetime_string_from_system()
	}
	
	var request_id = str(Time.get_unix_time_from_system())
	var topic = device_twin_reported_topic + request_id
	var message = JSON.stringify(reported_properties)
	
	debug_print("📋 디바이스 상태 보고: " + topic)
	mqtt_client.publish(topic, message, 1)

func request_device_twin():
	"""디바이스 트윈 전체 조회 요청"""
	if not is_connected_to_mqtt or not mqtt_client:
		return
	
	var request_id = str(Time.get_unix_time_from_system())
	var topic = "$iothub/twin/GET/?$rid=" + request_id
	
	debug_print("👥 디바이스 트윈 조회 요청: " + topic)
	mqtt_client.publish(topic, "", 1)

# =============================================================================
# 메시지 대기열 관리
# =============================================================================

func add_to_message_queue(message_type: String, message: String):
	"""메시지를 대기열에 추가"""
	if pending_messages.size() >= message_queue_max_size:
		pending_messages.pop_front()  # 오래된 메시지 제거
		debug_print("⚠️ 메시지 대기열 가득참, 오래된 메시지 제거")
	
	pending_messages.append({
		"type": message_type,
		"message": message,
		"timestamp": Time.get_unix_time_from_system()
	})
	
	debug_print("📋 메시지 대기열 추가: " + message_type + " (큐 크기: " + str(pending_messages.size()) + ")")

func process_message_queue():
	"""대기열의 메시지들을 처리"""
	if not is_connected_to_mqtt or not mqtt_client:
		return
	
	debug_print("📋 메시지 대기열 처리 시작 (크기: " + str(pending_messages.size()) + ")")
	
	for message_data in pending_messages:
		match message_data.type:
			"telemetry":
				mqtt_client.publish(telemetry_topic, message_data.message, 1)
			_:
				debug_print("❓ 알 수 없는 메시지 타입: " + message_data.type)
	
	pending_messages.clear()
	debug_print("✅ 메시지 대기열 처리 완료")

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
	
	if not local_test_mode:
		_send_telemetry()
		report_device_state()

func set_brightness(value: float):
	brightness = clamp(value, 0.0, 1.0)
	update_light_visual()
	debug_print("🔆 밝기 설정: " + str(int(brightness * 100)) + "%")
	
	if not local_test_mode:
		report_device_state()

func set_color(color: Color):
	light_color = color
	update_light_visual()
	debug_print("🎨 색상 변경: " + str(color))
	
	if not local_test_mode:
		report_device_state()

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

# =============================================================================
# 타이머 및 연결 관리
# =============================================================================

func setup_timers():
	"""타이머 설정"""
	# 텔레메트리 전송 타이머
	telemetry_timer = Timer.new()
	telemetry_timer.wait_time = 30.0  # 30초마다
	telemetry_timer.autostart = true
	telemetry_timer.timeout.connect(_send_telemetry)
	add_child(telemetry_timer)
	
	# 디바이스 트윈 동기화 타이머
	twin_sync_timer = Timer.new()
	twin_sync_timer.wait_time = 120.0  # 2분마다
	twin_sync_timer.autostart = true
	twin_sync_timer.timeout.connect(report_device_state)
	add_child(twin_sync_timer)
	
	# 하트비트 타이머 (연결 상태 확인)
	heartbeat_timer = Timer.new()
	heartbeat_timer.wait_time = 60.0  # 1분마다
	heartbeat_timer.autostart = true
	heartbeat_timer.timeout.connect(_check_connection_health)
	add_child(heartbeat_timer)

func setup_reconnect_timer():
	"""재연결 타이머 설정"""
	reconnect_timer = Timer.new()
	reconnect_timer.wait_time = 10.0  # 10초 후 재연결 시도
	reconnect_timer.one_shot = true
	reconnect_timer.timeout.connect(_attempt_reconnect)
	add_child(reconnect_timer)

func _check_connection_health():
	"""연결 상태 확인"""
	if local_test_mode:
		return
	
	if not is_connected_to_mqtt:
		debug_print("⚠️ MQTT 연결이 끊어진 상태 감지")
		_handle_connection_error()
	else:
		debug_print("✅ MQTT 연결 상태 양호")

func _handle_connection_error():
	"""연결 오류 처리"""
	is_connected_to_mqtt = false
	connection_retry_count += 1
	
	if connection_retry_count <= max_retry_attempts:
		debug_print("🔄 MQTT 재연결 시도 중... ({}/{})".format([connection_retry_count, max_retry_attempts]))
		reconnect_timer.start()
	else:
		debug_print("❌ 최대 재시도 횟수 초과, 연결 포기")
		connection_retry_count = 0

func _attempt_reconnect():
	"""재연결 시도"""
	if local_test_mode:
		return
	
	debug_print("🔄 MQTT 재연결 시도...")
	
	# 기존 연결 정리
	if mqtt_client:
		mqtt_client.disconnect_from_broker()
	
	# 새로운 연결 시도
	await get_tree().create_timer(1.0).timeout
	connect_to_mqtt()

# =============================================================================
# 사용자 인터페이스 및 디버깅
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
			KEY_G:
				set_color(Color.GREEN)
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
					force_telemetry_send()
			KEY_S:
				if not local_test_mode:
					report_device_state()
			KEY_H:
				show_help()
			KEY_Q:
				show_queue_status()
			KEY_F:
				if not local_test_mode:
					force_reconnect()
			KEY_ENTER:
				process_simple_command("turn_on")
			KEY_1:
				simulate_voice_command("turn_on")
			KEY_2:
				simulate_voice_command("turn_off")
			KEY_3:
				simulate_voice_command("toggle")
			KEY_0:
				debug_print("📊 현재 상태: " + str(get_device_status()))

func debug_print(message: String):
	"""디버그 출력"""
	if debug_mode:
		var timestamp = Time.get_datetime_string_from_system()
		print("[%s][MQTT][%s] %s" % [timestamp, device_id, message])

func check_connection_status():
	"""연결 상태 확인"""
	debug_print("=== 🔍 MQTT 연결 상태 진단 ===")
	debug_print("모드: " + ("로컬 테스트" if local_test_mode else "Azure IoT Hub MQTT"))
	debug_print("Hostname: " + iot_hub_hostname)
	debug_print("Port: " + str(mqtt_port))
	debug_print("Device ID: " + device_id)
	debug_print("SharedAccessKey 길이: " + str(shared_access_key.length()) + " characters")
	debug_print("MQTT 연결 상태: " + str(is_connected_to_mqtt))
	debug_print("재시도 횟수: " + str(connection_retry_count) + "/" + str(max_retry_attempts))
	debug_print("메시지 대기열 크기: " + str(pending_messages.size()))
	
	if not local_test_mode:
		debug_print("\n=== 📋 MQTT 토픽 정보 ===")
		debug_print("텔레메트리: " + telemetry_topic)
		debug_print("C2D: " + c2d_topic)
		debug_print("디바이스 트윈 desired: " + device_twin_desired_topic)
		debug_print("디바이스 트윈 reported: " + device_twin_reported_topic)
		debug_print("직접 메서드: " + direct_method_topic)
		
		debug_print("\n=== 🧪 SAS 토큰 테스트 ===")
		var test_token = generate_sas_token()
		if test_token != "":
			debug_print("✅ SAS 토큰 생성 성공")
			debug_print("토큰 시작: " + test_token.substr(0, min(50, test_token.length())) + "...")
		else:
			debug_print("❌ SAS 토큰 생성 실패")

func show_queue_status():
	"""대기열 상태 표시"""
	debug_print("=== 📋 메시지 대기열 상태 ===")
	debug_print("대기 중인 메시지 수: " + str(pending_messages.size()))
	debug_print("최대 대기열 크기: " + str(message_queue_max_size))
	
	if pending_messages.size() > 0:
		debug_print("대기열 내용:")
		for i in range(min(5, pending_messages.size())):
			var msg = pending_messages[i]
			debug_print("  [" + str(i) + "] " + msg.type + " - " + str(Time.get_unix_time_from_system() - msg.timestamp) + "초 전")

func toggle_test_mode():
	"""테스트 모드 전환"""
	local_test_mode = !local_test_mode
	debug_print("🔄 모드 전환: " + ("로컬 테스트" if local_test_mode else "Azure IoT Hub MQTT"))
	
	# 연결 정리
	if mqtt_client:
		mqtt_client.disconnect_from_broker()
		is_connected_to_mqtt = false
	
	pending_messages.clear()
	connection_retry_count = 0
	
	# 타이머들 정리
	for child in get_children():
		if child is Timer and child != reconnect_timer:
			child.queue_free()
	
	await get_tree().process_frame
	
	if local_test_mode:
		setup_local_test_mode()
	else:
		setup_mqtt_mode()

func force_telemetry_send():
	"""강제 텔레메트리 전송"""
	if local_test_mode:
		debug_print("⚠️ 로컬 테스트 모드에서는 텔레메트리 전송 불가")
		return
	
	debug_print("🧪 강제 텔레메트리 전송...")
	_send_telemetry()

func force_reconnect():
	"""강제 재연결"""
	if local_test_mode:
		debug_print("⚠️ 로컬 테스트 모드에서는 재연결 불가")
		return
	
	debug_print("🚀 강제 MQTT 재연결...")
	connection_retry_count = 0
	_handle_connection_error()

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

func show_help():
	"""도움말 출력"""
	debug_print("=== 🎮 MQTT Smart Light 조작법 ===")
	debug_print("스페이스: 전등 토글")
	debug_print("↑/↓: 밝기 조절")
	debug_print("R/G/B/W: 색상 변경 (빨강/초록/파랑/흰색)")
	debug_print("C: 연결 상태 확인")
	debug_print("M: 로컬/MQTT 모드 전환")
	debug_print("T: " + ("SAS 토큰 테스트" if local_test_mode else "강제 텔레메트리 전송"))
	debug_print("S: " + ("해당 없음" if local_test_mode else "디바이스 상태 보고"))
	debug_print("F: " + ("해당 없음" if local_test_mode else "강제 재연결"))
	debug_print("Q: 메시지 대기열 상태 확인")
	debug_print("H: 이 도움말 표시")
	debug_print("Enter: 직접 turn_on 명령 테스트")
	debug_print("1-3: 음성 명령 시뮬레이션 (켜기/끄기/토글)")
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
		"connectionStatus": is_connected_to_mqtt,
		"mode": "local" if local_test_mode else "mqtt",
		"queueSize": pending_messages.size(),
		"retryCount": connection_retry_count,
		"timestamp": Time.get_datetime_string_from_system()
	}

func simulate_voice_command(command: String):
	"""음성 명령 시뮬레이션 (테스트용)"""
	debug_print("🎤 음성 명령 시뮬레이션: '" + command + "'")
	process_simple_command(command)

func _notification(what):
	"""알림 처리"""
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		debug_print("🛑 Smart Light MQTT 종료 중...")
		
		# MQTT 연결 정리
		if mqtt_client and is_connected_to_mqtt:
			mqtt_client.disconnect_from_broker()
		
		get_tree().quit()
	elif what == NOTIFICATION_READY:
		await get_tree().create_timer(1.0).timeout
		if debug_mode:
			show_help()

# =============================================================================
# 성능 모니터링 및 최적화
# =============================================================================

func log_performance_stats():
	"""성능 통계 로깅"""
	if not debug_mode:
		return
	
	debug_print("=== 📈 MQTT 성능 통계 ===")
	debug_print("FPS: " + str(Engine.get_frames_per_second()))
	debug_print("메모리 사용량: " + str(OS.get_static_memory_usage()) + " bytes")
	debug_print("MQTT 연결 상태: " + str(is_connected_to_mqtt))
	debug_print("메시지 대기열 크기: " + str(pending_messages.size()))
	debug_print("연결 재시도 횟수: " + str(connection_retry_count))

# =============================================================================
# MQTT 특화 기능들
# =============================================================================

func send_custom_telemetry(data: Dictionary):
	"""사용자 정의 텔레메트리 전송"""
	if local_test_mode:
		return
	
	var message = JSON.stringify(data)
	
	if is_connected_to_mqtt and mqtt_client:
		debug_print("📤 사용자 정의 텔레메트리 전송")
		mqtt_client.publish(telemetry_topic, message, 1)
	else:
		add_to_message_queue("custom_telemetry", message)

func send_alert(alert_type: String, message: String):
	"""경고 메시지 전송"""
	if local_test_mode:
		return
	
	var alert_data = {
		"deviceId": device_id,
		"alertType": alert_type,
		"message": message,
		"severity": "warning",
		"timestamp": Time.get_datetime_string_from_system()
	}
	
	send_custom_telemetry(alert_data)

func handle_firmware_update_request(version: String, download_url: String):
	"""펌웨어 업데이트 요청 처리 (시뮬레이션)"""
	debug_print("🔄 === 펌웨어 업데이트 요청 ===")
	debug_print("요청된 버전: " + version)
	debug_print("다운로드 URL: " + download_url)
	
	# 실제 구현에서는 여기서 펌웨어 다운로드 및 설치 로직이 들어갑니다
	var update_status = {
		"deviceId": device_id,
		"updateStatus": "started",
		"targetVersion": version,
		"progress": 0,
		"timestamp": Time.get_datetime_string_from_system()
	}
	
	send_custom_telemetry(update_status)
	
	# 업데이트 진행 시뮬레이션
	simulate_firmware_update_progress(version)

func simulate_firmware_update_progress(version: String):
	"""펌웨어 업데이트 진행 시뮬레이션"""
	var progress_timer = Timer.new()
	progress_timer.wait_time = 2.0
	progress_timer.autostart = true
	add_child(progress_timer)
	
	var progress = 0
	var update_complete = false
	
	progress_timer.timeout.connect(func():
		progress += 20
		
		var status = {
			"deviceId": device_id,
			"updateStatus": "in_progress" if progress < 100 else "completed",
			"targetVersion": version,
			"progress": progress,
			"timestamp": Time.get_datetime_string_from_system()
		}
		
		send_custom_telemetry(status)
		debug_print("🔄 펌웨어 업데이트 진행률: " + str(progress) + "%")
		
		if progress >= 100:
			debug_print("✅ 펌웨어 업데이트 완료!")
			progress_timer.queue_free()
	)

# =============================================================================
# 에러 복구 및 자가 진단
# =============================================================================

func run_self_diagnostics():
	"""자가 진단 실행"""
	debug_print("🔍 === 자가 진단 시작 ===")
	
	var diagnostics = {
		"deviceId": device_id,
		"diagnostics": {
			"mqtt_connection": is_connected_to_mqtt,
			"sas_token_valid": generate_sas_token() != "",
			"light_hardware": light_source != null and light_bulb_mesh != null,
			"timers_running": telemetry_timer != null and telemetry_timer.is_stopped() == false,
			"queue_health": pending_messages.size() < message_queue_max_size * 0.8,
			"memory_usage": OS.get_static_memory_usage(),
			"fps": Engine.get_frames_per_second()
		},
		"timestamp": Time.get_datetime_string_from_system()
	}
	
	debug_print("진단 결과: " + str(diagnostics))
	send_custom_telemetry(diagnostics)
	
	return diagnostics

func auto_recovery():
	"""자동 복구 시도"""
	debug_print("🔧 자동 복구 프로세스 시작...")
	
	var diagnostics = run_self_diagnostics()
	var recovery_actions = []
	
	if not diagnostics.diagnostics.mqtt_connection:
		recovery_actions.append("mqtt_reconnect")
		force_reconnect()
	
	if not diagnostics.diagnostics.sas_token_valid:
		recovery_actions.append("token_refresh")
		mqtt_password = generate_sas_token()
	
	if diagnostics.diagnostics.queue_health == false:
		recovery_actions.append("queue_cleanup")
		# 오래된 메시지들 정리
		var current_time = Time.get_unix_time_from_system()
		pending_messages = pending_messages.filter(func(msg): return current_time - msg.timestamp < 300)  # 5분 이상 된 메시지 제거
	
	if recovery_actions.size() > 0:
		debug_print("🔧 복구 액션들: " + str(recovery_actions))
		
		var recovery_report = {
			"deviceId": device_id,
			"recoveryActions": recovery_actions,
			"timestamp": Time.get_datetime_string_from_system()
		}
		
		send_custom_telemetry(recovery_report)
	else:
		debug_print("✅ 복구가 필요한 문제 없음")

# MQTT 클라이언트 클래스가 없는 경우를 위한 더미 구현
class_name MQTTClient extends Node

signal broker_connected
signal broker_disconnected
signal broker_connection_failed
signal received_message(topic: String, message: String)

var is_connected: bool = false

func connect_to_broker(hostname: String, port: int, username: String, password: String, client_id: String, keep_alive: int, clean_session: bool, tls_options = null) -> int:
	debug_print("⚠️ MQTT 클라이언트는 더미 구현입니다. 실제 MQTT 라이브러리를 사용하세요.")
	return ERR_UNAVAILABLE

func disconnect_from_broker():
	is_connected = false
	broker_disconnected.emit()

func subscribe(topic: String, qos: int = 0) -> int:
	debug_print("📋 구독 시뮬레이션: " + topic)
	return OK

func publish(topic: String, message: String, qos: int = 0) -> int:
	debug_print("📤 발행 시뮬레이션: " + topic + " -> " + message.substr(0, min(50, message.length())))
	return OK

func cancel_request():
	pass

func debug_print(message: String):
	print("[MQTT_CLIENT] " + message)
