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
