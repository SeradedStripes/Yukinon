module commands

import config
import slack

pub const usage_text = 'Usage: `/yukinon ping <your message>`'

// parse_channel_ping returns the message that follows the ping subcommand.
pub fn parse_channel_ping(text string) !string {
	trimmed := text.trim_space()
	space := trimmed.index(' ') or { -1 }
	subcommand := if space == -1 { trimmed } else { trimmed[..space] }
	if subcommand != 'ping' && subcommand != 'p' && subcommand != 'channel-ping' {
		return error('unknown subcommand "${subcommand}"')
	}
	if space == -1 {
		return error('ping needs a message')
	}
	message := trimmed[space + 1..].trim_space()
	if message.len == 0 {
		return error('ping needs a message')
	}
	return message
}

// build_channel_ping_text builds the relayed message with a proper channel broadcast.
// Slack only broadcasts when the literal token <!channel> is present in the message text.
// The user supplied text is escaped so it does not break message formatting.
fn build_channel_ping_text(message string) string {
	return '<!channel> ${escape_mrkdwn(message)}'
}

// escape_mrkdwn escapes only `&` so it does not break JSON/HTML rendering.
fn escape_mrkdwn(text string) string {
	return text.replace('&', '&amp;')
}
// The bot prepends the Slack token `<!channel>` which must NOT be mangled.

// deliver_channel_ping posts the relayed ping and reports failures back to the invoking user.
// It runs in its own thread because Slack expects slash command envelopes to be acknowledged promptly.
pub fn deliver_channel_ping(cfg config.Config, command slack.SlashCommand, message string) {
	identity := slack.get_user_identity(cfg, command.user_id) or {
		eprintln('channel-ping failed to fetch user ${command.user_id}: ${err}')
		slack.post_response_url(command.response_url, 'Could not post your @channel ping: ${err}') or {
			eprintln('could not report the channel-ping failure to user ${command.user_id}: ${err}')
		}
		return
	}
	text := build_channel_ping_text(message)
	slack.post_channel_ping(cfg, command.channel_id, text, identity) or {
		eprintln('channel-ping failed for user ${command.user_id} in channel ${command.channel_id}: ${err}')
		slack.post_response_url(command.response_url, 'Could not post your @channel ping: ${err}') or {
			eprintln('could not report the channel-ping failure to user ${command.user_id}: ${err}')
		}
		return
	}
	println('posted channel ping for user ${command.user_id} in channel ${command.channel_id}')
}
