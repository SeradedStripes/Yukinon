module config

import os

// Config holds the runtime settings read from the environment.
pub struct Config {
pub:
	bot_token        string
	app_token        string
	allowed_user_ids []string
}

// load_config reads .env if it exists and then builds a Config from the environment.
// Variables already set in the process environment take precedence over .env.
pub fn load_config() !Config {
	load_dotenv('.env')!
	allowed_raw := required_env('SLACK_ALLOWED_USER_IDS')!
	return Config{
		bot_token:        required_env('SLACK_BOT_TOKEN')!
		app_token:        required_env('SLACK_APP_TOKEN')!
		allowed_user_ids: parse_user_id_list(allowed_raw)!
	}
}

// is_allowed_user reports whether a user id is on the slash command allowlist.
// Callers must only apply this check to slash commands.
pub fn (c Config) is_allowed_user(user_id string) bool {
	return user_id in c.allowed_user_ids
}

// parse_user_id_list parses a comma-separated list of Slack user ids.
// Blank entries are ignored and duplicates are removed.
fn parse_user_id_list(raw string) ![]string {
	mut ids := []string{}
	for part in raw.split(',') {
		id := part.trim_space()
		if id == '' {
			continue
		}
		if !id.contains_only('ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789') {
			return error('invalid Slack user id "${id}" in SLACK_ALLOWED_USER_IDS - expected comma-separated ids like U012ABCDEF')
		}
		if id !in ids {
			ids << id
		}
	}
	if ids.len == 0 {
		return error('SLACK_ALLOWED_USER_IDS must contain at least one Slack user id')
	}
	return ids
}

// load_dotenv loads KEY=VALUE pairs from path into the process environment.
// A missing file is not an error because hosting providers usually inject variables directly.
fn load_dotenv(path string) ! {
	if !os.exists(path) {
		return
	}
	content := os.read_file(path)!
	for key, value in parse_env_content(content) {
		if os.getenv_opt(key) == none {
			os.setenv(key, value, false)
		}
	}
}

// parse_env_content parses dotenv style content into a map.
// Blank lines and lines starting with # are ignored.
// Surrounding single or double quotes are stripped from values.
// Inline comments are stripped from unquoted values.
fn parse_env_content(content string) map[string]string {
	mut values := map[string]string{}
	for raw_line in content.split('\n') {
		line := raw_line.trim_space()
		if line.len == 0 || line.starts_with('#') {
			continue
		}
		body := if line.starts_with('export ') { line[7..].trim_space() } else { line }
		eq := body.index('=') or { continue }
		key := body[..eq].trim_space()
		if key.len == 0 {
			continue
		}
		mut value := body[eq + 1..].trim_space()
		if is_quoted(value) {
			value = value[1..value.len - 1]
		} else if hash := value.index(' #') {
			value = value[..hash].trim_space()
		}
		values[key] = value
	}
	return values
}

fn is_quoted(value string) bool {
	if value.len < 2 {
		return false
	}
	double_quoted := value.starts_with('"') && value.ends_with('"')
	single_quoted := value.starts_with("'") && value.ends_with("'")
	return double_quoted || single_quoted
}

fn required_env(key string) !string {
	value := os.getenv(key)
	if value.len == 0 {
		return error('missing required environment variable ${key} - copy .env.example to .env and fill it in')
	}
	return value
}
