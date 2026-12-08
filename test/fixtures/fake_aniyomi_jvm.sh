#!/usr/bin/env bash
# Stands in for AniyomiMainKt --stdio in the desktop host's tests: the same
# framing, with STRING ids on purpose — the engine once answered that way and
# the host dropped every response, so the tests must keep proving it matches.
set -u

emit() { printf '%s\n' "$1"; }

while IFS= read -r line; do
  id=$(printf '%s\n' "$line" | sed -n 's/.*"id":\([0-9][0-9]*\).*/\1/p')
  method=$(printf '%s\n' "$line" | sed -n 's/.*"method":"\([^"]*\)".*/\1/p')
  case "$method" in
    loadJar)
      emit "{\"event\":\"jarLoaded\",\"channelId\":1,\"jarUrl\":\"fake\"}"
      emit "{\"id\":\"$id\",\"result\":1}"
      ;;
    listProviders)
      emit "{\"id\":\"$id\",\"result\":[{\"name\":\"FakeProvider\",\"lang\":\"en\",\"mainUrl\":\"https://example.com\",\"sections\":[\"home\"]}]}"
      ;;
    uiAction)
      action=$(printf '%s\n' "$line" | sed -n 's/.*"action":"\([^"]*\)".*/\1/p')
      if [ "$action" = "home" ]; then
        emit "{\"id\":\"$id\",\"result\":{\"names\":[],\"sections\":[{\"name\":\"home\",\"items\":[]}]}}"
      else
        emit "{\"id\":\"$id\",\"error\":{\"type\":\"IllegalArgumentException\",\"message\":\"unknown action $action\"}}"
      fi
      ;;
    dispose)
      emit "{\"id\":\"$id\",\"result\":null}"
      exit 0
      ;;
    *)
      emit "{\"id\":\"$id\",\"error\":{\"type\":\"UnsupportedOperationException\",\"message\":\"$method\"}}"
      ;;
  esac
done
