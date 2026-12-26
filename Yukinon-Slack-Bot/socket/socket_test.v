module socket

import config
import net.websocket
import slack
import time

fn fake_config() config.Config {
	return config.Config{
		bot_token:        'xoxb-fake'
		app_token:        'xapp-fake'
		allowed_user_ids: ['U1']
	}
}

fn test_plan_envelope_hello_needs_no_ack() {
	envelope := slack.parse_envelope('{"type":"hello","num_connections":1}')!
	plan := plan_envelope(envelope, fake_config())
	assert plan.ack == ''
	assert !plan.should_deliver
}

fn test_plan_envelope_unhandled_type_acks_empty() {
	envelope := slack.parse_envelope('{"envelope_id":"e1","type":"events_api","payload":{}}')!
	plan := plan_envelope(envelope, fake_config())
	assert plan.ack == '{"envelope_id":"e1","payload":{}}'
	assert !plan.should_deliver
	// Non-slash envelopes are not subject to the slash command allowlist.
	assert !plan.user_not_allowed
}

fn test_plan_envelope_denies_user_not_on_allowlist() {
	raw := '{"envelope_id":"e5","type":"slash_commands","payload":{"command":"/yukinon","text":"channel-ping hello there","user_id":"U2","channel_id":"C1","response_url":"https://hooks.slack.com/x"}}'
	plan := plan_envelope(slack.parse_envelope(raw)!, fake_config())
	assert plan.ack.contains('ephemeral')
	assert plan.ack.contains('not allowed')
	assert plan.user_not_allowed
	assert !plan.should_deliver
}

fn test_plan_envelope_allowlist_runs_before_usage_check() {
	raw := '{"envelope_id":"e6","type":"slash_commands","payload":{"command":"/yukinon","text":"bogus hi","user_id":"U2","channel_id":"C1","response_url":"https://hooks.slack.com/x"}}'
	plan := plan_envelope(slack.parse_envelope(raw)!, fake_config())
	assert plan.ack.contains('not allowed')
	assert !plan.ack.contains('Usage')
	assert plan.user_not_allowed
	assert !plan.should_deliver
}

fn test_plan_envelope_wrong_command_acks_ephemeral() {
	raw := '{"envelope_id":"e2","type":"slash_commands","payload":{"command":"/other","text":"channel-ping hi","user_id":"U1","channel_id":"C1","response_url":"https://hooks.slack.com/x"}}'
	plan := plan_envelope(slack.parse_envelope(raw)!, fake_config())
	assert plan.ack.contains('ephemeral')
	assert plan.ack.contains('e2')
	assert !plan.should_deliver
}

fn test_plan_envelope_usage_acks_ephemeral() {
	raw := '{"envelope_id":"e3","type":"slash_commands","payload":{"command":"/yukinon","text":"bogus hi","user_id":"U1","channel_id":"C1","response_url":"https://hooks.slack.com/x"}}'
	plan := plan_envelope(slack.parse_envelope(raw)!, fake_config())
	assert plan.ack.contains('ephemeral')
	assert plan.ack.contains('channel-ping')
	assert !plan.should_deliver
}

fn test_plan_envelope_valid_channel_ping_delivers() {
	raw := '{"envelope_id":"e4","type":"slash_commands","payload":{"command":"/yukinon","text":"channel-ping hello there","user_id":"U1","channel_id":"C1","response_url":"https://hooks.slack.com/x"}}'
	plan := plan_envelope(slack.parse_envelope(raw)!, fake_config())
	assert plan.ack == '{"envelope_id":"e4","payload":{}}'
	assert plan.should_deliver
	assert !plan.user_not_allowed
	assert plan.message == 'hello there'
	assert plan.command.user_id == 'U1'
}

struct FakeSlackState {
mut:
	received chan string
}

fn fake_slack_on_attached(mut client websocket.ServerClient, _state &FakeSlackState) ! {
	client.client.write_string('{"type":"hello","num_connections":1}')!
	client.client.write_string('{"envelope_id":"e-usage","type":"slash_commands","payload":{"command":"/yukinon","text":"bogus hi","user_id":"U1","channel_id":"C1","response_url":"https://hooks.slack.com/x"}}')!
	client.client.write_string('{"envelope_id":"e-other","type":"events_api","payload":{}}')!
}

fn fake_slack_on_message(mut _client websocket.Client, msg &websocket.Message, state &FakeSlackState) ! {
	if msg.opcode == .text_frame {
		state.received.try_push(msg.payload.bytestr())
	}
}

// test_socket_envelopes_over_localhost_websocket exercises the real websocket callback against a fake Slack server.
fn test_socket_envelopes_over_localhost_websocket() ! {
	mut server := websocket.new_server(.ip, 30127, '/ws')
	state := &FakeSlackState{
		received: chan string{cap: 8}
	}
	server.on_attached_ref(fake_slack_on_attached, state)
	server.on_message_ref(fake_slack_on_message, state)
	spawn server.listen()

	cfg := fake_config()
	mut client := websocket.new_client('ws://127.0.0.1:30127/ws')!
	client.on_message_ref(on_socket_message, &cfg)
	client.connect()!
	listener := spawn client.listen()

	mut acks := []string{}
	for acks.len < 2 {
		select {
			ack := <-state.received {
				acks << ack
			}
			5 * time.second {
				assert false, 'timed out waiting for socket mode acknowledgements'
			}
		}
	}
	// Give a wrongly acknowledged hello message a chance to arrive before asserting there were exactly two acks.
	time.sleep(200 * time.millisecond)
	assert state.received.len == 0
	joined := acks.join('\n')
	assert joined.contains('"envelope_id":"e-usage"')
	assert joined.contains('ephemeral')
	assert joined.contains('channel-ping')
	assert joined.contains('"envelope_id":"e-other","payload":{}')

	client.close(1000, 'done') or {}
	listener.wait() or {}
}

fn test_next_backoff_caps_at_thirty_seconds() {
	assert next_backoff(1) == 2
	assert next_backoff(16) == 30
	assert next_backoff(30) == 30
}
