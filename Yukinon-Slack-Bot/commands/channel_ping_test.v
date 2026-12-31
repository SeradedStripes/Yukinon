module commands

fn test_parse_channel_ping() {
	assert parse_channel_ping('ping hello world')! == 'hello world'
	assert parse_channel_ping('  ping   spaced out  ')! == 'spaced out'
}

fn test_parse_channel_ping_accepts_aliases() {
	assert parse_channel_ping('p hello world')! == 'hello world'
	assert parse_channel_ping('channel-ping hello world')! == 'hello world'
}

fn test_parse_channel_ping_rejects_unknown_subcommand() {
	mut failed := false
	parse_channel_ping('deploy now') or { failed = true }
	assert failed
}

fn test_parse_channel_ping_rejects_missing_message() {
	mut failed := false
	parse_channel_ping('ping') or { failed = true }
	parse_channel_ping('ping   ') or { failed = true }
	parse_channel_ping('') or { failed = true }
	assert failed
}

fn test_build_channel_ping_text_is_a_real_broadcast() {
	text := build_channel_ping_text('meeting in five')
	assert text == '<!channel> meeting in five'
}

fn test_build_channel_ping_text_escapes_ampersand() {
	text := build_channel_ping_text('fish & chips')
	assert text == '<!channel> fish &amp; chips'
}
