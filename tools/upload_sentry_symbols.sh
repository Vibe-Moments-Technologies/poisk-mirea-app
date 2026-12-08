#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${SENTRY_AUTH_TOKEN:-}" ]]; then
  printf '%s\n' '::notice::Sentry symbol upload skipped: SENTRY_AUTH_TOKEN is not configured.'
  exit 0
fi

dart run sentry_dart_plugin
