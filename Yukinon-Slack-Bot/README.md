# Yukinon Slack Bot

This is the Slack bot for Yukinon, written in V with no dependencies outside the standard library.

It runs over Slack Socket Mode so it needs no public HTTP endpoint.

## Layout

- `main.v` is the entry point and only wires config into the socket runner.
- `config/` reads the environment and `.env`.
- `slack/` is the Slack protocol layer with envelope types, acknowledgements, and Web API calls.
- `socket/` owns the websocket connection, reconnect backoff, and envelope routing.
- `commands/` holds one file per slash command, starting with `channel_ping.v`.
- Shared code lives in the lowest module that needs it so imports never cycle.

## What it does

- It connects to Slack over a websocket using Socket Mode.
- `/yukinon ping <text>` makes the bot post `<text>` to the current channel as the invoking user.
- The posted message starts with the special token `<!channel>` so Slack broadcasts it to everyone in the channel.
- The bot uses the invoking user's display name and avatar so the message looks like it came from them.
- The message still shows the app tag because it is posted by the bot.

## Slack app setup

- Create an app at https://api.slack.com/apps and add it to your workspace.
- Open **Socket Mode** in the app settings and enable it.
- Generate an app-level token under **Basic Information** with the `connections:write` scope.
- Open **Slash Commands** in the app settings and create a command named `/yukinon`.
- Leave the request URL empty because Socket Mode delivers slash commands over the websocket.
- Open **OAuth & Permissions** and add the bot token scopes listed below.
- Reinstall the app to the workspace after changing scopes.
- Copy the **Bot User OAuth Token** and the app-level token into your env configuration.
- Invite the bot into every channel where it should post with `/invite @Yukinon`.

## Permissions

### App-level token scope

- `connections:write` is required for Socket Mode.
This scope belongs to the app-level token (`xapp-...`) and is used to open the websocket connection with `apps.connections.open`.

### Bot token scopes

- `commands` is required to receive the `/yukinon` slash command.
- `chat:write` is required to post the channel ping with `chat.postMessage` and to clean it up with `chat.update`.
- `chat:write.customize` is required to post the message with the invoking user's name and avatar.
- `users:read` is required to fetch the invoking user's display name and avatar with `users.info`.

No other bot token scopes are required by the current bot.

### App features

- **Socket Mode** must be enabled.
- A **Slash Command** named `/yukinon` must exist.
The request URL can be empty because Socket Mode delivers the command payload over the websocket.

### Channel access

- The bot must be invited to any channel where it should post.
Use `/invite @Yukinon` in the target channel.

## Environment

- Copy `.env.example` to `.env` and fill in `SLACK_BOT_TOKEN` and `SLACK_APP_TOKEN`.
- Set `SLACK_ALLOWED_USER_IDS` to the comma-separated Slack user ids that may use slash commands.
- Variables already set in the process environment take precedence over `.env`.

## Run

```sh
v run .
```

The bot opens a Socket Mode connection to Slack and reconnects with backoff if the connection drops.

No hosting, tunnel, or public HTTPS endpoint is needed for local development.

## Usage

```text
/yukinon ping standup starts in five minutes
```

The bot posts a message like this to the current channel as that user:

```text
@channel standup starts in five minutes
```

Slack renders `<!channel>` as a highlighted `@channel` mention that notifies everyone in the channel.

Typing the plain text `@channel` yourself does not ping anyone because Slack only treats `<!channel>` as a broadcast.

## Behaviour notes

- Every slash command envelope is acknowledged over the websocket within three seconds.
- The relayed post then happens in a background thread so a slow Slack API call cannot delay the acknowledgement.
- If posting fails the bot sends the invoking user an ephemeral error message through the Slack `response_url`.
- Invalid usage replies with an ephemeral usage acknowledgement instead of posting anything.
- Envelopes that are not slash commands are acknowledged empty so Slack does not redeliver them.
- Only user ids listed in `SLACK_ALLOWED_USER_IDS` can use slash commands and everyone else gets an ephemeral denial.
- The allowlist applies only to slash commands and deliberately does not gate other Socket Mode envelopes.

## Test

```sh
v test .
```

## Troubleshooting

- `not_in_channel` means the bot was not invited to the channel yet.
- `missing_scope` means the app was not reinstalled after adding scopes.
- `invalid_auth` means the bot token or the app token in the environment is wrong.
- `ratelimited` on the socket connection opens means wait for the reconnect backoff to finish.
- No response in Slack usually means Socket Mode is not enabled or the bot process is not connected.
