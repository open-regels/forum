# Answer with our plugin, Dutch texts and font. Build from the root of the repository:
#   docker build -f build/Dockerfile -t forum .
#
# Plugins are compiled in, so we build the program ourselves, from the source of the
# version that the official image has. The rest of that image stays as it is.
FROM apache/answer:2.0.4@sha256:3ac15158b418508290f1ea5d1494b6f528fdb92463a307dd0ac7a57cb8eefa33 AS answer

# The commit of the tag v2.0.4. It must be the version of the image above; the last
# stage checks that.
FROM scratch AS source
ADD https://github.com/apache/answer.git#463c137c08db72ebce76901d5150e8ffbb84902a /

# Not with Answer's own "answer build": that takes the newest version of every
# dependency. This uses the lock files of Answer.
FROM node:24.24.0-alpine@sha256:deb5d6677935319519001805859a80efb24b45a7e9e291f574809f3b938eba6f AS ui
RUN npm install --global pnpm@9.7.0
WORKDIR /src
COPY --from=source /ui/package.json /ui/pnpm-lock.yaml /ui/pnpm-workspace.yaml /ui/.npmrc ui/
RUN cd ui && pnpm install --frozen-lockfile --ignore-scripts
COPY --from=source /ui ui
COPY --from=source /i18n i18n
COPY --from=source /configs configs
COPY plugins/video-embed/*.ts ui/src/plugins/video_embed/
RUN echo "export const video_embed = () => import('./video_embed').then((module) => module.default);" \
  > ui/src/plugins/index.ts
RUN cd ui && pnpm vitest run src/plugins && pnpm build

FROM golang:1.27.5-alpine3.24@sha256:73ccbb50bd7aee45389a12248d61e76f144a841429551fd6208201b535b09868 AS program
WORKDIR /src
COPY --from=source /go.mod /go.sum ./
RUN go mod download
COPY --from=source / .
COPY --from=ui /src/ui/build ui/build
COPY plugins/video-embed/*.go plugins/video-embed/
RUN printf 'package main\n\nimport _ "github.com/apache/answer/plugins/video-embed"\n' > cmd/answer/plugins.go
# The one change to Answer itself: its Content-Security-Policy is fixed in the code and
# blocks videos from another host. Subtitles fall under media-src too. Fails when Answer
# changes that line.
ARG MEDIA_ORIGIN=https://forummediammttgvcchi7nq.blob.core.windows.net
RUN file=internal/base/middleware/header.go \
  && test "$(grep -c "connect-src 'self'\"$" $file)" = 1 \
  && sed -i "s|connect-src 'self'\"$|connect-src 'self'; media-src 'self' $MEDIA_ORIGIN\"|" $file \
  && grep -qF "media-src 'self' $MEDIA_ORIGIN\"" $file
RUN CGO_ENABLED=0 go test ./plugins/... ./internal/base/middleware/
RUN CGO_ENABLED=0 go build -trimpath -o /answer -ldflags="-s -w \
  -X github.com/apache/answer/cmd.Version=$(sed -n 's/^VERSION=//p' Makefile) \
  -X github.com/apache/answer/cmd.Revision=463c137" ./cmd/answer

FROM python:3.14.10-alpine3.25@sha256:d5fe583f72c4f47abe7ba4c360cf54c02173371c090d1fd65d4a50e51e809fba AS i18n
WORKDIR /src
COPY build/requirements.txt build/
RUN pip install --no-cache-dir --require-hashes --only-binary :all: -r build/requirements.txt
COPY --from=answer /data/i18n answer-i18n
COPY scripts/build-i18n.py scripts/
COPY i18n i18n
# Which build this is; the forum shows it at the bottom of every page.
ARG BUILD_SHA=local
ARG BUILD_RUN=
RUN BUILD_SHA="$BUILD_SHA" BUILD_RUN="$BUILD_RUN" python scripts/build-i18n.py answer-i18n /out

FROM golang:1.27.5-alpine3.24@sha256:73ccbb50bd7aee45389a12248d61e76f144a841429551fd6208201b535b09868 AS prepare
WORKDIR /src
COPY build/prepare/go.mod build/prepare/go.sum ./
RUN go mod download
COPY build/prepare/main.go ./
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /forum-prepare .

FROM answer
COPY --from=program /answer /tmp/answer
# Stops when only one of the two versions at the top was changed.
RUN test "$(/tmp/answer --version | head -n 1)" = "$(answer --version | head -n 1)" \
  && mv /tmp/answer /usr/bin/answer
COPY --from=prepare /forum-prepare /usr/bin/forum-prepare
COPY --from=i18n /out /usr/share/forum/i18n
COPY theme/fonts/*.woff2 theme/images/*.png /usr/share/forum/branding/
COPY build/entrypoint.sh /forum-entrypoint.sh
# The official image runs as root. Ours does not, so /data must belong to this user.
RUN adduser -D -H -u 10001 forum && chown -R forum:forum /data
USER forum
# Not 80: an ordinary user may not open that port everywhere.
EXPOSE 8080
# Not /healthz: that also answers while Answer is still installing.
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s \
  CMD curl -fsS http://localhost:8080/answer/api/v1/siteinfo > /dev/null || exit 1
ENTRYPOINT ["/forum-entrypoint.sh"]
