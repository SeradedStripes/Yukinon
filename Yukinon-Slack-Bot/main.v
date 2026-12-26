module main

fn main() {
	config := load_config() or {
		eprintln('failed to load config: ${err}')
		exit(1)
	}
	println('Yukinon Slack Bot connecting to Slack in socket mode')
	run_socket_mode(config)
}
