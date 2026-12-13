#!/usr/bin/env bash
# Log in to the head node as the cluster user (cfd).
source "$(dirname "$0")/lib.sh"
"$MP" exec "$HEAD_NAME" -- sudo -iu cfd
