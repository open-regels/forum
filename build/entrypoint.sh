#!/bin/bash
# Replaces Answer's own /entrypoint.sh. "upgrade" rewrites /data/i18n at every start,
# and "run" reads it once, so our language files must be copied after the one and
# before the other.
set -e

/usr/bin/forum-prepare # configuration, first installation; see build/prepare
/usr/bin/answer init   # folders under /data; does nothing else once installed
/usr/bin/answer upgrade

cp /usr/share/forum/i18n/*.yaml /data/i18n/
# Answer serves only a few folders under uploads; branding is one of them.
mkdir -p /data/uploads/branding
cp /usr/share/forum/branding/* /data/uploads/branding/
# So that a deployment can see which build answers.
echo "${BUILD_SHA:-local}" > /data/uploads/branding/build.txt

exec /usr/bin/answer run -C /data/
