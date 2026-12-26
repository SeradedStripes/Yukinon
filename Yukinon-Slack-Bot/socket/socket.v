module socket

import commands
import config
import log
import net.websocket
import slack
import time

// run_socket_mode keeps a Slack Socket Mode websocket connection open and reconnects with backoff.
pub fn run_socket_mode(cfg config.Config) {
	mut backoff_seconds := 1
	for {
		ws_url := slack.open_socket_url(cfg.app_token) or {
			eprintln('failed to open socket mode connection: ${err}')
			time.sleep(backoff_seconds * time.second)
			backoff_seconds = next_backoff(backoff_seconds)
			continue
		}
		mut logger := &log.Log{}
		logger.set_level(.warn)
		mut ws := websocket.new_client(ws_url, logger: logger) or {
			eprintln('failed to create socket mode client: ${err}')
			time.sleep(backoff_seconds * time.second)
			backoff_seconds = next_backoff(backoff_seconds)
			continue
		}
		ws.on_message_ref(on_socket_message, &cfg)
		ws.connect() or {
			eprintln('failed to connect socket mode websocket: ${err}')
			ws.dispose()
			time.sleep(backoff_seconds * time.second)
			backoff_seconds = next_backoff(backoff_seconds)
			continue
		}
		println('connected to Slack in socket mode')
		backoff_seconds = 1
		ws.listen() or {
			eprintln('socket mode connection ended: ${err}')
		}
		ws.dispose()
		println('reconnecting to Slack in socket mode')
		time.sleep(backoff_seconds * time.second)
	}
}

fn next_backoff(current int) int {
	grown := current * 2
	if grown > 30 {
		return 30
	}
	return grown
}

// EnvelopePlan is the decision made for one envelope before anything is sent or spawned.
struct EnvelopePlan {
pub:
	ack              string
	should_deliver   bool
	user_not_allowed bool
	command          slack.SlashCommand
	message          string
}

// plan_envelope decides the acknowledgement for an envelope and whether it should deliver a channel ping.
// An empty ack means the envelope must not be acknowledged at all.
// The user allowlist is only checked for slash commands so other envelope types stay unaffected.
fn plan_envelope(envelope slack.Envelope, cfg config.Config) EnvelopePlan {
	if envelope.envelope_id == '' {
		return EnvelopePlan{}
	}
	if envelope.typ != 'slash_commands' {
		return EnvelopePlan{
			ack: slack.build_empty_ack(envelope.envelope_id)
		}
	}
	command := envelope.payload
	if !cfg.is_allowed_user(command.user_id) {
		return EnvelopePlan{
			ack:              slack.build_ephemeral_ack(envelope.envelope_id, 'You are not allowed to use /yukinon.')
			user_not_allowed: true
		}
	}
	if command.command != '/yukinon' {
		return EnvelopePlan{
			ack: slack.build_ephemeral_ack(envelope.envelope_id, 'This connection only handles the /yukinon command.')
		}
	}
	if command.user_id == '' || command.channel_id == '' || command.response_url == '' {
		return EnvelopePlan{
			ack: slack.build_ephemeral_ack(envelope.envelope_id, 'Could not process that slash command.')
		}
	}
	message := commands.parse_channel_ping(command.text) or {
		return EnvelopePlan{
			ack: slack.build_ephemeral_ack(envelope.envelope_id, commands.usage_text)
		}
	}
	return EnvelopePlan{
		ack:            slack.build_empty_ack(envelope.envelope_id)
		should_deliver: true
		command:        command
		message:        message
	}
}

// on_socket_message handles one websocket message from Slack.
// Errors are logged instead of returned so one bad message cannot kill the listener.
fn on_socket_message(mut ws websocket.Client, msg &websocket.Message, cfg &config.Config) ! {
	if msg.opcode != .text_frame {
		return
	}
	raw := msg.payload.bytestr()
	envelope := slack.parse_envelope(raw) or {
		eprintln('invalid socket mode envelope: ${err}')
		return
	}
	plan := plan_envelope(envelope, *cfg)
	if envelope.envelope_id == '' {
		println('received socket mode ${envelope.typ} message with nothing to acknowledge')
		return
	}
	if plan.user_not_allowed {
		eprintln('rejected slash command from user ${envelope.payload.user_id} who is not on the allowlist')
	}
	if plan.ack != '' {
		ws.write_string(plan.ack) or {
			eprintln('failed to acknowledge envelope ${envelope.envelope_id}: ${err}')
		}
	}
	if plan.should_deliver {
		// The acknowledgement is already sent so the relay can finish in a thread and report failures with response_url.
		spawn commands.deliver_channel_ping(*cfg, plan.command, plan.message)
	}
}
