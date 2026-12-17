#!/bin/sh
# Usage: docker build -t redis-commander:test . && sh test/docker-config.sh redis-commander:test
set -eu

docker run --rm -i --network none --read-only --tmpfs /tmp:mode=1777 \
    --user 12001:12001 --cap-drop ALL --security-opt no-new-privileges \
    --entrypoint sh "${1:?Pass the image to test}" -eu <<'TEST'
export NODE_CONFIG_DIR=/tmp/templates NODE_APP_INSTANCE=smoke
export REPLACE_CONFIG_ENV=TEST_LABEL TEST_LABEL=instance-loaded
mkdir "$NODE_CONFIG_DIR"
echo '{"redis":{"defaultLabel":"TEST_LABEL"}}' > "$NODE_CONFIG_DIR/local-smoke.json"
busybox chmod 0555 "$NODE_CONFIG_DIR"

# The instance template and the image defaults must both reach node-config.
./docker/entrypoint.sh --test
runtime=/tmp/redis-commander/config
NODE_CONFIG_DIR="$runtime" node -e '
    const assert = require("assert");
    const config = require("config");
    assert.strictEqual(config.get("redis.defaultLabel"), process.env.TEST_LABEL);
    assert.ok(config.has("server.port"));
'
test "$(stat -c %a "$runtime/local-smoke.json")" = 600
grep -q TEST_LABEL "$NODE_CONFIG_DIR/local-smoke.json"

# Do not silently fall back to defaults if an instance file cannot be copied.
busybox chmod 000 "$NODE_CONFIG_DIR/local-smoke.json"
if RUNTIME_CONFIG_DIR=/tmp/second ./docker/entrypoint.sh --test > /tmp/output 2>&1; then
    echo 'Unexpected success with an unreadable instance file' >&2
    exit 1
fi
grep -q 'ERROR: Failed to copy config file.*local-smoke.json' /tmp/output
TEST
