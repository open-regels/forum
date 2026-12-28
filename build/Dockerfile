# Answer with our Dutch texts and font. Build from the root of the repository:
#   docker build -f build/Dockerfile -t forum .
#
# Answer itself is the official image, unchanged. It gets a build stage of its own
# when the first plugin arrives, because plugins are compiled in.
FROM apache/answer:2.0.4@sha256:3ac15158b418508290f1ea5d1494b6f528fdb92463a307dd0ac7a57cb8eefa33 AS answer

FROM python:3.14.10-alpine3.25@sha256:d5fe583f72c4f47abe7ba4c360cf54c02173371c090d1fd65d4a50e51e809fba AS i18n
WORKDIR /src
COPY build/requirements.txt build/
RUN pip install --no-cache-dir --require-hashes --only-binary :all: -r build/requirements.txt
COPY --from=answer /data/i18n answer-i18n
COPY scripts/build-i18n.py scripts/
COPY i18n i18n
RUN python scripts/build-i18n.py answer-i18n /out

FROM golang:1.27.5-alpine3.24@sha256:73ccbb50bd7aee45389a12248d61e76f144a841429551fd6208201b535b09868 AS prepare
WORKDIR /src
COPY build/prepare/go.mod build/prepare/go.sum ./
RUN go mod download
COPY build/prepare/main.go ./
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /forum-prepare .

FROM answer
COPY --from=prepare /forum-prepare /usr/bin/forum-prepare
COPY --from=i18n /out /usr/share/forum/i18n
COPY theme/fonts/*.woff2 theme/images/*.png /usr/share/forum/branding/
COPY build/entrypoint.sh /forum-entrypoint.sh
# In the language file, because Answer reads that into memory: the forum then reports the build that
# answers. A file under /data/uploads would not do, since an old and a new container share it.
ARG BUILD_SHA=local
RUN sed -i "s/^ui:\$/ui:\n  forum_build: '$BUILD_SHA'/" /usr/share/forum/i18n/nl_NL.yaml \
  && grep -q "forum_build: '$BUILD_SHA'" /usr/share/forum/i18n/nl_NL.yaml
# The official image runs as root. Ours does not, so /data must belong to this user.
RUN adduser -D -H -u 10001 forum && chown -R forum:forum /data
USER forum
# Not 80: an ordinary user may not open that port everywhere.
EXPOSE 8080
# Not /healthz: that also answers while Answer is still installing.
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s \
  CMD curl -fsS http://localhost:8080/answer/api/v1/siteinfo > /dev/null || exit 1
ENTRYPOINT ["/forum-entrypoint.sh"]
