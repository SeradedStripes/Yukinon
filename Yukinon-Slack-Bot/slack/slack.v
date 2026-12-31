module slack

import config
import json2
import net.http

const slack_api_base = 'https://slack.com/api'

// Envelope is a Slack Socket Mode envelope.
// Messages without an envelope_id such as the hello message do not need an acknowledgement.
pub struct Envelope {
pub mut:
	envelope_id string
	typ         string @[json: 'type']
	payload     SlashCommand
}

// SlashCommand is the subset of a slash command payload in a Socket Mode envelope that this bot uses.
pub struct SlashCommand {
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

struct SectionText {
pub:
	typ      string @[json: 'type']
	text     string
	verbatim bool
}

struct SectionBlock {
pub:
	typ  string @[json: 'type']
	text SectionText
}

struct Attachment {
pub:
	fallback string
	blocks   []SectionBlock
}

struct ChatPostMessagePingRequest {
pub:
	channel     string
	text        string
	attachments []Attachment
	username    string @[omitempty]
	icon_url    string @[omitempty]
}

struct UserProfile {
pub mut:
	display_name string
	real_name    string
	image_72     string
}

struct SlackUser {
pub mut:
	profile UserProfile
}

struct UsersInfoResponse {
pub mut:
	ok      bool
	err_str string @[json: 'error']
	user    SlackUser
}

// UserIdentity holds the display name and avatar used when posting as a user.
pub struct UserIdentity {
pub:
	username string
	icon_url string
}

// get_user_identity fetches a user's display name and avatar for message customization.
pub fn get_user_identity(cfg config.Config, user_id string) !UserIdentity {
	mut header := http.new_header()
	header.add_custom('Authorization', 'Bearer ${cfg.bot_token}') or { return err }
	resp := http.fetch(
		method: .get
		url:    '${slack_api_base}/users.info?user=${user_id}'
		header: header
	)!
	if resp.status_code != 200 {
		return error('slack users.info returned HTTP ${resp.status_code}: ${resp.body}')
	}
	parsed := json2.decode[UsersInfoResponse](resp.body, json2.DecoderOptions{})!
	if !parsed.ok {
		return error('slack users.info failed: ${parsed.err_str}')
	}
	mut name := parsed.user.profile.display_name
	if name == '' {
		name = parsed.user.profile.real_name
	}
	if name == '' {
		return error('slack users.info returned no display name for user ${user_id}')
	}
	return UserIdentity{
		username: name
		icon_url: parsed.user.profile.image_72
	}
}

struct ChatUpdateRequest {
pub:
	channel     string
	ts          string
	text        string
	blocks      []SectionBlock
	attachments []Attachment
}

struct ChatPostMessageResponse {
pub mut:
	ok      bool
	err_str string @[json: 'error']
	ts      string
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
pub fn parse_envelope(raw string) !Envelope {
	return json2.decode[Envelope](raw, json2.DecoderOptions{})!
}

// build_empty_ack builds an acknowledgement with no payload for a handled envelope.
pub fn build_empty_ack(envelope_id string) string {
	ack := EmptyAck{
		envelope_id: envelope_id
		payload:     EmptyAckPayload{}
	}
	return json2.encode(ack)
}

// build_ephemeral_ack builds an acknowledgement that shows text only to the invoking user.
pub fn build_ephemeral_ack(envelope_id string, text string) string {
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
pub fn open_socket_url(app_token string) !string {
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

// post_chat_message posts text to a channel using the bot token.
pub fn post_chat_message(cfg config.Config, channel_id string, text string) ! {
	payload := ChatPostMessageRequest{
		channel: channel_id
		text:    text
	}
	mut header := http.new_header(key: .content_type, value: 'application/json')
	header.add_custom('Authorization', 'Bearer ${cfg.bot_token}') or { return err }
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

fn ping_section(text string) SectionBlock {
	return SectionBlock{
		typ:  'section'
		text: SectionText{
			typ:      'mrkdwn'
			text:     text
			verbatim: true
		}
	}
}

// post_channel_ping posts a message that pings @channel and then updates it to a clean block layout.
// Slack strips <!channel> from normal bot message text and blocks but still notifies when the token is inside a legacy attachment.
// The message is posted with the mention in an attachment, then updated to blocks with the attachment removed.
pub fn post_channel_ping(cfg config.Config, channel_id string, text_with_token string, identity UserIdentity) ! {
	plain := text_with_token.replace('<!channel>', '@channel')
	initial := ChatPostMessagePingRequest{
		channel:     channel_id
		text:        plain
		attachments: [
			Attachment{
				fallback: text_with_token
				blocks:   [ping_section(text_with_token)]
			},
		]
		username:    identity.username
		icon_url:    identity.icon_url
	}
	mut header := http.new_header(key: .content_type, value: 'application/json')
	header.add_custom('Authorization', 'Bearer ${cfg.bot_token}') or { return err }
	resp := http.fetch(
		method: .post
		url:    '${slack_api_base}/chat.postMessage'
		data:   json2.encode(initial)
		header: header
	)!
	if resp.status_code != 200 {
		return error('slack chat.postMessage returned HTTP ${resp.status_code}: ${resp.body}')
	}
	posted := json2.decode[ChatPostMessageResponse](resp.body, json2.DecoderOptions{})!
	if !posted.ok {
		return error('slack chat.postMessage failed: ${posted.err_str}')
	}
	if posted.ts == '' {
		return error('slack chat.postMessage returned no message timestamp')
	}
	update := ChatUpdateRequest{
		channel:     channel_id
		ts:          posted.ts
		text:        plain
		blocks:      [ping_section(text_with_token)]
		attachments: []Attachment{}
	}
	update_resp := http.fetch(
		method: .post
		url:    '${slack_api_base}/chat.update'
		data:   json2.encode(update)
		header: header
	)!
	if update_resp.status_code != 200 {
		return error('slack chat.update returned HTTP ${update_resp.status_code}: ${update_resp.body}')
	}
	updated := json2.decode[SlackApiResponse](update_resp.body, json2.DecoderOptions{})!
	if !updated.ok {
		return error('slack chat.update failed: ${updated.err_str}')
	}
}

// post_response_url sends an ephemeral follow-up message to the invoking user.
// Slack only accepts these within thirty minutes of the slash command invocation.
pub fn post_response_url(response_url string, text string) ! {
	payload := EphemeralResponse{
		response_type: 'ephemeral'
		text:          text
	}
	resp := http.post_json(response_url, json2.encode(payload))!
	if resp.status_code < 200 || resp.status_code > 299 {
		return error('posting to response_url returned HTTP ${resp.status_code}: ${resp.body}')
	}
}
