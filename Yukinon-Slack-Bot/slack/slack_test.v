module slack

fn test_parse_envelope_slash_command() {
	raw := '{"envelope_id":"12345","type":"slash_commands","accepts_response_payload":true,"payload":{"command":"/yukinon","text":"channel-ping hello world","user_id":"U42","channel_id":"C42","response_url":"https://hooks.slack.com/commands/T1/2/abc","team_id":"T1","trigger_id":"123.456"}}'
	envelope := parse_envelope(raw)!
	assert envelope.envelope_id == '12345'
	assert envelope.typ == 'slash_commands'
	assert envelope.payload.command == '/yukinon'
	assert envelope.payload.text == 'channel-ping hello world'
	assert envelope.payload.user_id == 'U42'
	assert envelope.payload.channel_id == 'C42'
	assert envelope.payload.response_url == 'https://hooks.slack.com/commands/T1/2/abc'
}

fn test_parse_envelope_hello_has_no_envelope_id() {
	envelope := parse_envelope('{"type":"hello","num_connections":1}')!
	assert envelope.typ == 'hello'
	assert envelope.envelope_id == ''
}

fn test_parse_envelope_rejects_invalid_json() {
	mut failed := false
	parse_envelope('not json') or { failed = true }
	assert failed
}

fn test_build_empty_ack() {
	assert build_empty_ack('12345') == '{"envelope_id":"12345","payload":{}}'
}

fn test_build_ephemeral_ack() {
	ack := build_ephemeral_ack('12345', 'hi there')
	assert ack == '{"envelope_id":"12345","payload":{"response_type":"ephemeral","text":"hi there"}}'
}
