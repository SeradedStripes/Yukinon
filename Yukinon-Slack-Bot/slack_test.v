module main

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

fn test_parse_channel_ping() {
	assert parse_channel_ping('channel-ping hello world')! == 'hello world'
	assert parse_channel_ping('  channel-ping   spaced out  ')! == 'spaced out'
}

fn test_parse_channel_ping_rejects_unknown_subcommand() {
	mut failed := false
	parse_channel_ping('deploy now') or { failed = true }
	assert failed
}

fn test_parse_channel_ping_rejects_missing_message() {
	mut failed := false
	parse_channel_ping('channel-ping') or { failed = true }
	parse_channel_ping('channel-ping   ') or { failed = true }
	parse_channel_ping('') or { failed = true }
	assert failed
}

fn test_build_channel_ping_text_is_a_real_broadcast() {
	text := build_channel_ping_text('U42', 'meeting in five')
	assert text.contains('<!channel>')
	assert text.contains('<@U42>')
	assert text.contains('meeting in five')
}

fn test_build_channel_ping_text_escapes_user_markup() {
	text := build_channel_ping_text('U42', 'hi <!everyone> & <@U999>')
	assert text.contains('&lt;!everyone&gt;')
	assert text.contains('&amp;')
	assert !text.contains('<!everyone>')
	assert text.split('<!channel>').len == 2
}

fn test_next_backoff_caps_at_thirty_seconds() {
	assert next_backoff(1) == 2
	assert next_backoff(16) == 30
	assert next_backoff(30) == 30
}
