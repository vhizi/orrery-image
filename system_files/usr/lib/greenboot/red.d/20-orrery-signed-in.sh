#!/usr/bin/bash
# Runs after a check has failed, just before greenboot restarts. With nobody signed in, let it. Otherwise never restart by
# itself: our service stops greenboot here, and asks. This waits, because greenboot restarts as soon as it ends.
/usr/libexec/orrery/boot-health signed-in || exit 0
systemctl start orrery-checks-failed.service
sleep infinity
