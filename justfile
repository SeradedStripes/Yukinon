# Build the Slack bot binary into Yukinon-Slack-Bot/yukinon_slack_bot.
build:
	cd Yukinon-Slack-Bot && v -prod -o yukinon_slack_bot .

# Run the Slack bot with v run.
run:
	cd Yukinon-Slack-Bot && v run .

# Run the Slack bot tests and vet checks.
test:
	cd Yukinon-Slack-Bot && v vet . && v test .
