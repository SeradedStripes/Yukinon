module main

import json2
import net.http

const slack_api_base = 'https://slack.com/api'

const usage_text = 'Usage: `/yukinon channel-ping <your message>`'

// Envelope is a Slack Socket Mode envelope.
// Messages without an envelope_id such as the hello message do not need an acknowledgement.
struct Envelope {
pub mut:
	envelope_id string
	typ         string @[json: 'type']
	payload     SlashCommand
}

// SlashCommand is the subset of a slash command payload in a Socket Mode envelope that this bot uses.
struct SlashCommand {
pub mut:
	command      string
	text         string
	user_id      string
	channel_id   string
	response_url string
	team_id      string
	trigger_id   string
}

// SlackApiResponse is the subset of a Slack Web API response that this bot checks.
struct SlackApiResponse {
pub mut:
	ok      bool
	err_str string @[json: 'error']
}

struct ConnectionsOpenResponse {
pub mut:
	ok      bool
	url     string
	err_str string @[json: 'error']
}

struct ChatPostMessageRequest {
pub:
	channel string
	text    string
}

struct EphemeralResponse {
pub:
	response_type string
	text          string
}

struct EmptyAckPayload {}

struct EmptyAck {
pub:
	envelope_id string
	payload     EmptyAckPayload
}

struct EphemeralAck {
pub:
	envelope_id string
	payload     EphemeralResponse
}

// parse_envelope parses one raw Socket Mode websocket message.
fn parse_envelope(raw string) !Envelope {
	return json2.decode[Envelope](raw, json2.DecoderOptions{})!
}

// build_empty_ack builds an acknowledgement with no payload for a handled envelope.
fn build_empty_ack(envelope_id string) string {
	ack := EmptyAck{
		envelope_id: envelope_id
		payload:     EmptyAckPayload{}
	}
	return json2.encode(ack)
}

// build_ephemeral_ack builds an acknowledgement that shows text only to the invoking user.
fn build_ephemeral_ack(envelope_id string, text string) string {
	ack := EphemeralAck{
		envelope_id: envelope_id
		payload:     EphemeralResponse{
			response_type: 'ephemeral'
			text:          text
		}
	}
	return json2.encode(ack)
}

// open_socket_url asks Slack for a fresh Socket Mode websocket URL using the app-level token.
fn open_socket_url(app_token string) !string {
	mut header := http.new_header(key: .content_type, value: 'application/json')
	header.add_custom('Authorization', 'Bearer ${app_token}') or { return err }
	resp := http.fetch(
		method: .post
		url:    '${slack_api_base}/apps.connections.open'
		data:   ''
		header: header
	)!
	if resp.status_code != 200 {
		return error('slack apps.connections.open returned HTTP ${resp.status_code}: ${resp.body}')
	}
	parsed := json2.decode[ConnectionsOpenResponse](resp.body, json2.DecoderOptions{})!
	if !parsed.ok {
		return error('slack apps.connections.open failed: ${parsed.err_str}')
	}
	if parsed.url == '' {
		return error('slack apps.connections.open returned no websocket url')
	}
	return parsed.url
}

// parse_channel_ping returns the message that follows the channel-ping subcommand.
fn parse_channel_ping(text string) !string {
	trimmed := text.trim_space()
	space := trimmed.index(' ') or { -1 }
	subcommand := if space == -1 { trimmed } else { trimmed[..space] }
	if subcommand != 'channel-ping' {
		return error('unknown subcommand "${subcommand}"')
	}
	if space == -1 {
		return error('channel-ping needs a message')
	}
	message := trimmed[space + 1..].trim_space()
	if message.len == 0 {
		return error('channel-ping needs a message')
	}
	return message
}

// build_channel_ping_text builds the relayed message with a proper channel broadcast.
// Slack only broadcasts when the literal token <!channel> is present in the message text.
// The invoker is mentioned so the relay is attributed to them.
// The user supplied text is escaped first so it cannot inject other mentions.
fn build_channel_ping_text(user_id string, message string) string {
	return '<!channel> <@${user_id}> asked me to post this on their behalf:\n${escape_mrkdwn(message)}'
}

// escape_mrkdwn escapes the characters Slack treats as markup in message text.
// The ampersand must be escaped first so the other escapes are not double escaped.
fn escape_mrkdwn(text string) string {
	return text.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')
}

// post_chat_message posts text to a channel using the bot token.
fn post_chat_message(config Config, channel_id string, text string) ! {
	payload := ChatPostMessageRequest{
		channel: channel_id
		text:    text
	}
	mut header := http.new_header(key: .content_type, value: 'application/json')
	header.add_custom('Authorization', 'Bearer ${config.bot_token}') or { return err }
	resp := http.fetch(
		method: .post
		url:    '${slack_api_base}/chat.postMessage'
		data:   json2.encode(payload)
		header: header
	)!
	if resp.status_code != 200 {
		return error('slack chat.postMessage returned HTTP ${resp.status_code}: ${resp.body}')
	}
	parsed := json2.decode[SlackApiResponse](resp.body, json2.DecoderOptions{})!
	if !parsed.ok {
		return error('slack chat.postMessage failed: ${parsed.err_str}')
	}
}

// post_response_url sends an ephemeral follow-up message to the invoking user.
// Slack only accepts these within thirty minutes of the slash command invocation.
fn post_response_url(response_url string, text string) ! {
	payload := EphemeralResponse{
		response_type: 'ephemeral'
		text:          text
	}
	resp := http.post_json(response_url, json2.encode(payload))!
	if resp.status_code < 200 || resp.status_code > 299 {
		return error('posting to response_url returned HTTP ${resp.status_code}: ${resp.body}')
	}
}

// deliver_channel_ping posts the relayed ping and reports failures back to the invoking user.
// It runs in its own thread because Slack expects slash command envelopes to be acknowledged promptly.
fn deliver_channel_ping(config Config, command SlashCommand, message string) {
	text := build_channel_ping_text(command.user_id, message)
	post_chat_message(config, command.channel_id, text) or {
		eprintln('channel-ping failed for user ${command.user_id} in channel ${command.channel_id}: ${err}')
		post_response_url(command.response_url, 'Could not post your @channel ping: ${err}') or {
			eprintln('could not report the channel-ping failure to user ${command.user_id}: ${err}')
		}
		return
	}
	println('posted channel ping for user ${command.user_id} in channel ${command.channel_id}')
}
