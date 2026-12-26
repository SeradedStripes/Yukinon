module main

import config
import socket

fn main() {
	cfg := config.load_config() or {
		eprintln('failed to load config: ${err}')
		exit(1)
	}
	println('Yukinon Slack Bot connecting to Slack in socket mode')
	socket.run_socket_mode(cfg)
}
