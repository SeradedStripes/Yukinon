module config

fn test_parse_env_content_basic() {
	values := parse_env_content('SLACK_BOT_TOKEN=xoxb-test\nSLACK_APP_TOKEN=xapp-test\n')
	assert values['SLACK_BOT_TOKEN'] == 'xoxb-test'
	assert values['SLACK_APP_TOKEN'] == 'xapp-test'
}

fn test_parse_env_content_ignores_comments_and_blank_lines() {
	values := parse_env_content('# a comment\n\n   \nKEY=value\n')
	assert values.len == 1
	assert values['KEY'] == 'value'
}

fn test_parse_env_content_strips_quotes() {
	values := parse_env_content('DOUBLE="hello world"\nSINGLE=\'hello world\'\n')
	assert values['DOUBLE'] == 'hello world'
	assert values['SINGLE'] == 'hello world'
}

fn test_parse_env_content_export_prefix_and_spaces() {
	values := parse_env_content('export KEY = value with spaces \n')
	assert values['KEY'] == 'value with spaces'
}

fn test_parse_env_content_inline_comment() {
	values := parse_env_content('KEY=value # a comment\n')
	assert values['KEY'] == 'value'
}

fn test_parse_env_content_skips_lines_without_equals() {
	values := parse_env_content('not a pair\nKEY=value\n')
	assert values.len == 1
	assert values['KEY'] == 'value'
}

fn test_parse_env_content_empty_value() {
	values := parse_env_content('KEY=\n')
	assert values['KEY'] == ''
}

fn test_parse_user_id_list_single() {
	assert parse_user_id_list('U012ABCDEF')! == ['U012ABCDEF']
}

fn test_parse_user_id_list_multiple_with_spaces() {
	assert parse_user_id_list('U012ABCDEF, W345XYZ678 ,U9ZZ9')! == ['U012ABCDEF', 'W345XYZ678',
		'U9ZZ9']
}

fn test_parse_user_id_list_ignores_blank_entries_and_duplicates() {
	assert parse_user_id_list('U012ABCDEF,,U012ABCDEF,')! == ['U012ABCDEF']
}

fn test_parse_user_id_list_rejects_empty_list() {
	mut rejected := 0
	for raw in ['', ' , , '] {
		_ := parse_user_id_list(raw) or {
			rejected++
			[]string{}
		}
	}
	assert rejected == 2
}

fn test_parse_user_id_list_rejects_invalid_ids() {
	mut rejected := 0
	for raw in ['U-123', 'u012abcdef', 'U012 ABCDEF'] {
		_ := parse_user_id_list(raw) or {
			rejected++
			[]string{}
		}
	}
	assert rejected == 3
}

fn test_is_allowed_user() {
	cfg := Config{
		allowed_user_ids: ['U012ABCDEF', 'W345XYZ678']
	}
	assert cfg.is_allowed_user('U012ABCDEF')
	assert cfg.is_allowed_user('W345XYZ678')
	assert !cfg.is_allowed_user('U999NOPE99')
	assert !cfg.is_allowed_user('')
}
