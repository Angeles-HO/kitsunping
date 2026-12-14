#!/bin/sh

set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
SETUP="$ROOT_DIR/setup.sh"

grep -Fq 'Want to install KitsunApp? (better administration and control for apps)' "$SETUP"
grep -Fq 'VER_KAPP="v2.1.0"' "$SETUP"
grep -Fq 'https://github.com/Angeles-HO/KitsunpingApp/releases/download/${VER_KAPP}/app-release.apk' "$SETUP"
app_prompt=$(sed -n '/^if \[ "${BOOTMODE:-false}" = "true" \]; then$/,/^fi$/p' "$SETUP")
[ -n "$app_prompt" ]
normal_output=$(BOOTMODE=true VER_KAPP=v2.1.0 sh -c "$app_prompt")
recovery_output=$(BOOTMODE=false VER_KAPP=v2.1.0 sh -c "$app_prompt")
printf '%s\n' "$normal_output" | grep -Fq '/v2.1.0/app-release.apk'
[ -z "$recovery_output" ]
if grep -Eq '^[[:space:]]*[^#[:space:]][^=]*=' "$ROOT_DIR/target.prop"; then
	printf '%s\n' 'Unexpected default app mapping in target.prop' >&2
	exit 1
fi

printf '%s\n' 'ok'