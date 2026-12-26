module commands

import config
import slack

pub const usage_text = 'Usage: `/yukinon channel-ping <your message>`'

// parse_channel_ping returns the message that follows the channel-ping subcommand.
pub fn parse_channel_ping(text string) !string {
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

// deliver_channel_ping posts the relayed ping and reports failures back to the invoking user.
// It runs in its own thread because Slack expects slash command envelopes to be acknowledged promptly.
pub fn deliver_channel_ping(cfg config.Config, command slack.SlashCommand, message string) {
	text := build_channel_ping_text(command.user_id, message)
	slack.post_chat_message(cfg, command.channel_id, text) or {
		eprintln('channel-ping failed for user ${command.user_id} in channel ${command.channel_id}: ${err}')
		slack.post_response_url(command.response_url, 'Could not post your @channel ping: ${err}') or {
			eprintln('could not report the channel-ping failure to user ${command.user_id}: ${err}')
		}
		return
	}
	println('posted channel ping for user ${command.user_id} in channel ${command.channel_id}')
}
