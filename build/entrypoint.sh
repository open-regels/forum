#!/bin/bash
# The steps of Answer's own /entrypoint.sh, with our files put in place in between.
# "upgrade" rewrites /data/i18n at every start, and "run" reads it once, so our
# language files must be copied after the one and before the other.
set -e

/usr/bin/answer init
/usr/bin/answer upgrade

cp /usr/share/forum/i18n/*.yaml /data/i18n/
# Answer serves only a few folders under uploads; branding is one of them.
mkdir -p /data/uploads/branding
cp /usr/share/forum/branding/* /data/uploads/branding/

exec /usr/bin/answer run -C /data/
