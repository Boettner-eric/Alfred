# Sourced by the calendar scripts.

# A json file's contents, or {} when it doesn't exist yet
json_or_empty() {
	if [ -s "$1" ]; then cat "$1"; else echo '{}'; fi
}
