# Community forum of open-regels.nl

A Q&A forum for people who model, publish and apply rules. It runs on
[Apache Answer](https://answer.apache.org) with a theme and plugins, without a fork.

**Status:** live at <https://community.open-regels.nl>, and still under construction. Phase 1 (platform
and theme) is done; the first plugin shows our own videos as a player. [deploy/azure](deploy/azure/README.md) describes production,
and [SECURITY-PIPELINE.md](SECURITY-PIPELINE.md#build-provenance) how to see which build runs there. Read
[docs/verification.md](docs/verification.md) for what Answer can and cannot do, which decisions
are open, and where the theme differs from the design.

## Versions

| Component | Version | Pinned in |
| --- | --- | --- |
| Apache Answer | 2.0.4 | `build/Dockerfile`, by tag and digest, and its source by commit |
| PostgreSQL | 17 | `deploy/docker-compose.yml`, by tag and digest |

## Run locally

You need Docker with Compose.

```bash
docker compose -f deploy/docker-compose.yml up -d --build
scripts/check-forum.sh   # waits until the forum is ready
scripts/apply-theme.py   # look, topics and community rules; safe to repeat
```

Then open <http://localhost:9080> and log in with
`beheerder@example.org` and `local-only-admin`.

These are throwaway credentials, and the forum only listens on your own machine. To change them
or the port, copy `deploy/.env.example` to `deploy/.env` before the first start.

Known problem: on a new installation the first registration by email fails with a database error.
Try again and it works. [Why](docs/verification.md#the-first-registration-fails-on-postgresql).

Stop the forum with `down`. Add `-v` to delete its data as well:

```bash
docker compose -f deploy/docker-compose.yml down
```

## Change something

| What | Where | Then |
| --- | --- | --- |
| Look, header, footer, sidebar, community rules | `theme/` | `scripts/apply-theme.py` |
| Topics | `theme/topics.json` | `scripts/apply-theme.py` |
| Dutch texts | `i18n/nl_NL.*.yaml` | start again with `--build` |

The script does not change the description of a topic that already exists in the forum. A topic that
you remove stays there as an ordinary tag; delete it by hand if nobody uses it.

When you upgrade Answer, change its version in `build/Dockerfile`, and the commit of its source with
it. The build fails if the two differ, if one of our Dutch texts no longer fits, or if Answer changed
the one line that we replace: its Content-Security-Policy, which would block the videos. Check the look by hand: the styles depend on Answer's markup.

## Add a video

The 19 ALEF how-to videos are in a public container on Azure, see
[deploy/azure](deploy/azure/README.md#public-media). The plugin `video-embed` shows them as a player.
Pleio, where they come from, keeps its own copies: a change there does not reach the forum.

1. **Prepare the video.** It must be able to start before it has fully loaded. This does not change the
   picture or the sound:
   `ffmpeg -i in.mp4 -map 0 -c copy -movflags +faststart My_video.mp4`
2. **Prepare the subtitles** as WebVTT, with the same name: `My_video.vtt`. In names, use only letters,
   digits, `_` and `-`. To turn an SRT file into WebVTT: start it with the line `WEBVTT` and an empty line,
   and write the times with a point instead of a comma (`00:00:04.349`). Write `&` as `&amp;` and `<` as
   `&lt;` in the text, or the browser hides what follows. Save it as UTF-8.
3. **Upload both** with your own Azure account. Set the type and the cache header; for the subtitles the
   type is `text/vtt`:

   ```bash
   az storage blob upload --auth-mode login --account-name forummediammttgvcchi7nq \
     --container-name alef-videos --file My_video.mp4 --name My_video.mp4 \
     --content-type video/mp4 --content-cache-control "public, max-age=31536000, immutable"
   ```

   Browsers keep a file for a year, so give a changed video a new name.
4. **Post a question,** and an answer with the video as a link in a paragraph of its own. The text of the
   link is the name of the player for screen readers, so use the title and the duration:

   ```markdown
   [Video: Hoe werkt het? (2:55 min)](https://forummediammttgvcchi7nq.blob.core.windows.net/alef-videos/My_video.mp4)

   [Download de video (47 MB)](https://…/My_video.mp4) · [Ondertitels (.vtt)](https://…/My_video.vtt)
   ```

   The second paragraph stays as it is, also for readers without JavaScript. Then accept the answer.

The player needs the plugin **Video's** to be on, with the address of the container as its setting (in the
administration, under the plugins). Only links directly under that address become a player. Videos in
another storage account also need that account in `MEDIA_ORIGIN` in `build/Dockerfile`; otherwise the
browser blocks them.

To try the player locally, serve a folder with videos on this machine, with CORS for the forum. Start the
stack with `MEDIA_ORIGIN` set to that address, and give the plugin the same address.

`scripts/import-alef-videos.py` and `scripts/seed-alef-videos.py` did steps 1 to 4 for the first 19
videos. Their input is in `docs/alef-videos-handoff/`, which is not in git either.

## Layout

| Path | Contents |
| --- | --- |
| `build/` | Image: Answer with our plugins, language files and font |
| `deploy/` | Local stack, and production on Azure in `deploy/azure/` |
| `i18n/` | Dutch texts that Answer lacks |
| `plugins/` | Our plugins for Answer, compiled into the image |
| `scripts/` | Apply the theme, build the language files, check a running forum |
| `theme/` | Styles, HTML, topics, community rules, font and icon |
| `docs/verification.md` | Phase 0: what Answer supports, with evidence |

The design handoff is in `docs/community-forum-handoff/` on the machines of the developers. It is
input, and is deliberately not in git.

## Branches

`acc` is the default branch. Work happens on a branch per phase.

## Licence

[EUPL-1.2](LICENSE). Apache Answer itself is licensed under Apache-2.0, and the
font Noto Sans under the [SIL Open Font License](theme/fonts/OFL.txt).
