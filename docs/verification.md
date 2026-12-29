# Phase 0: verification

Checked on 28 December 2026 against **Apache Answer 2.0.4** (revision `463c137`) and
`apache/answer-plugins` at `72e876b`.

The numbers V1–V10, D1–D19, P1–P5 and Q1–Q7 refer to the design handoff
(`docs/community-forum-handoff/`, kept outside git).

How to read the evidence:

- **Live**: tested on the local stack in `deploy/`, with PostgreSQL 17.
- **Source**: read in the source of the pinned version. Paths are relative to the
  `apache/answer` repository unless stated otherwise.

## Summary

| # | Question | Answer | Consequence |
| --- | --- | --- | --- |
| V1 | Replace header and footer | **Partly** | Add the site header above Answer's own bar; restyle that bar instead of replacing it |
| V2 | Recommended and required tags | **Partly** | "At least one topic" is enforced; "exactly one" is not |
| V3 | Topic selector as eight cards | **No** | Keep Answer's tag input; its suggestion list can be styled |
| V4 | Catalogue link rendering | **Yes, in the browser** | Without JavaScript the reader sees the plain link |
| V5 | "Koppel regel" button | **Yes** | Button and dialog in the toolbar; no separate form field on the ask page |
| V6 | Keycloak login | **Partly** | Login works; claims are never refreshed and citizens are let in. Needs our own connector |
| V7 | User labels | **Partly** | No place for a label in Answer; possible only with a script that adds it to the page |
| V8 | Official answer | **No** | Decision needed, see [the options](#v8-options-for-the-official-answer) |
| V9 | Questions per regel | **Yes, with a limit** | Search on the URL works, up to 60 characters |
| V10 | Block government email domains | **No** | Only an allowlist exists. Decision needed, see [V10](#v10-email-domain-restriction) |

Five findings were not on the list and matter as much:
[Dutch](#dutch-is-mostly-missing), [who counts as Overheid](#sso-does-not-mean-overheid),
[BSN](#the-forum-client-must-never-receive-a-bsn),
[the first registration](#the-first-registration-fails-on-postgresql) and
[database TLS](#the-unattended-installer-cannot-use-tls).

## Results

### V1. Header and footer replacement

**Partly.**

- Head, CSS, header, footer and sidebar HTML are settings with an admin API:
  `PUT /answer/admin/api/siteinfo/custom-css-html`. Live: accepted, and present in the
  server-rendered HTML. The theme can therefore be applied by a script.
- Each field holds at most 65,536 characters. Live: one more is refused.
- The custom header is inserted at the top of `<body>`, **outside** the React app
  (`ui/src/components/Customize/index.tsx`). It knows neither the router nor the logged-in
  user: links in it reload the page, and a name and avatar would need our own script.
- "Vragen", "Onderwerpen" and "Gebruikers" are in Answer's side navigation
  (`ui/src/components/SideNav/index.tsx`), not in its top bar. On small screens that
  navigation moves to the menu behind the hamburger button in the top bar. Hiding the top
  bar removes the only navigation on mobile, plus notifications and the account menu.

**Consequence:** put the logo bar, brown band and main menu in the custom header. Restyle
Answer's own bar (`#header`) and side navigation (`#pcSideNav`) as the community bar.

### V2. Recommended and required tags

**Partly.** Live, with the eight topics set as recommended tags and "required" on:

| Question with | Result |
| --- | --- |
| only a free tag | refused: "Please enter at least one required tag" |
| one topic and a free tag | accepted |
| **two topics** | **accepted** |
| one topic and five free tags | accepted by the API; only the form stops at five tags |

The check is `ExistRecommend` in `internal/service/tag_common/tag_common.go`. The tags must
exist before they can be set as recommended.

**Consequence:** D11 becomes "at least one topic". The hint text can ask for one, and
moderators can correct.

### V3. Topic selector as choice cards

**No.** The ask page has no plugin slot, and `ui/src/components/TagSelector/index.tsx` is
one controlled input for topics and free tags together. Driving it from an outside script
would break on small changes in Answer.

**Consequence:** keep the tag input. On focus it lists the recommended tags under their own
heading. Every option has the tag as its `id`, so CSS can lay the list out as a grid and add
the descriptions.

### V4. Catalogue link rendering

**Yes, in the browser.** A plugin of type `render` or `editor` gets the content element of a
question or answer through its `useRender` hook (`ui/src/utils/pluginKit/index.ts`).

Server-side is not possible: the `Parser` plugin type exists in `plugin/parser.go`, but
nothing in Answer calls it.

Live: a bare URL is stored as an ordinary link, and the server-rendered page contains it. So
the page stays readable without JavaScript, or when the catalogue is down.

**Built on 29 December 2026:** `plugins/video-embed` is the first plugin that works this way, see
[The video plugin](#the-video-plugin).

### V5. Editor button

**Yes.** Plugins of type `editor` are placed in the toolbar (`ui/src/components/Editor/index.tsx`,
`PluginSlot`). `embed-basic` in `answer-plugins` is a working example with a dialog.

**Consequence:** the separate field "Over welke regel of dienst gaat uw vraag?" on the ask
page has no slot. Its function moves to the toolbar button.

### V6. Keycloak login

**Partly.** Live, with the official `connector-basic` 1.2.12 against the local `ronl` realm of
`ronl-business-api` (Keycloak 23): login works, an account is created, and the complete
userinfo response is stored in `user_external_login.meta_info`.

What does not work:

- **Claims are not refreshed.** Live: a claim added after the first login did not appear after
  a second login. For a known user, `ExternalLogin` returns before it stores anything
  (`internal/service/user_external_login/user_external_login_service.go`). P1 requires a
  refresh.
- **No access rule.** Live: `test-citizen-utrecht` got an account like anyone else.
- An existing account with the same email address is refused, not linked
  (source, same file). Someone who first registered by email must link the organisation
  account from their settings.
- `display_name` holds 30 characters (`internal/entity/user_entity.go`). A longer name from
  Keycloak must be shortened first (source; not tested).

Settings needed for this realm: it has no `profile` or `email` scope, so the scope must be
`openid` only, and the client needs its own mappers for `email`, `email_verified`, `name` and
`preferred_username`.

**Consequence:** write our own small connector, based on the official one. It checks the role,
stores only the claims we need in the plugin storage (`plugin/kv_storage.go`) and refreshes them
at every login.

### V7. User labels

**Partly.**

- Storage: yes, through the plugin storage.
- Display: Answer has no label field and no plugin slot next to a name. Live: `user_info` holds
  only `id`, `username`, `rank`, `display_name`, `avatar`, `website`, `location`, `language`,
  `status` and `suspended_until`.
- The front-end code of an enabled plugin is loaded on every page. It can add the label next to
  links to `/users/<name>`, using an endpoint of our own (`plugin/agent.go`).
- The users page is a fixed list without filters or slots (`ui/src/pages/Users/index.tsx`).

**Consequence:** the label is feasible in all places without a fork, but it depends on Answer's
markup and needs a test at every upgrade. The filters "Overheid" and "Extern" would need a page
of our own (plugin type `route`).

### V8. Official answer

**No.** There is no field, sort order or slot for it. The order is fixed in
`internal/repo/answer/answer_repo.go`: accepted, then votes, then age. The options are
[below](#v8-options-for-the-official-answer).

### V9. Questions per regel

**Yes, with a limit.** Live: searching for the full URL finds the questions that contain it, and
no others. The search term is limited to 60 characters, including a filter such as
`is:question`.

**Consequence:** search on the identifier of the regel when the URL is longer. The sidebar of
the question page has no plugin slot, so "4 andere vragen gaan over deze regel" goes with the
catalogue line in the question itself.

### V10. Email domain restriction

**No.** `allow_email_domains` is an allowlist (`pkg/checker/email.go`). Live:

- with a list, every other domain is refused, and external developers can come from anywhere;
- the same list also applies to new SSO accounts (source, same file as V6);
- an entry such as `!utrecht.nl` does not exclude that domain;
- a user can register with a private address and then change it to a `utrecht.nl` address.

Options:

| Option | Effect | Drawback |
| --- | --- | --- |
| **A. No block** | "Overheid" is given only through SSO, so an email user always shows "Extern". The login page explains it | Government staff can still register as Extern |
| B. Filter in front of Answer | A small proxy refuses listed domains on the registration and email-change calls | An extra component to maintain |
| C. Everyone through Keycloak | Keycloak checks the domain, and there is one login | Changes D7; external accounts in Keycloak |

**Recommendation: A.** D9 exists to keep the label honest, and the label is already honest
without the block.

## V8: options for the official answer

| Option | What the reader gets | Effort | Trade-off |
| --- | --- | --- | --- |
| **A. Label only** | Brown frame and header on the question page, "✓ Officieel" in the list. The answer stays in its normal place | Medium | Depends on Answer's markup, like V7 |
| B. Label and visually first | As A, moved to the top with CSS | Medium | Screen readers and the tab key follow the old order, a risk for WCAG 1.3.2 and 2.4.3 |
| C. Contribute to Answer | A real feature, correct order, also without JavaScript | Large | Not in our hands whether or when it is accepted |
| D. Drop it | Only the "Platformteam" label next to the name | None | No distinction between a team member's answer and the position of the platform |

In A and B the mark is stored in the plugin storage. It cannot be written to Answer's own
activity history, so the plugin keeps its own log. That deviates from P4.

**Recommendation: A**, with C as a later improvement. A shares nearly all its machinery with the
user label, which is needed anyway.

## Other findings

### Dutch is mostly missing

`i18n/nl_NL.yaml` has 942 of the 1,660 texts in `en_US.yaml`, and 740 of those are identical to
the English text. About 200 texts are really translated.

Dutch is also not in the list of languages (`i18n/i18n.yaml`). Live: `LANGUAGE=nl_NL` works at
installation, but **saving the interface settings silently changes the language to English**.

**Consequence:** supply our own `nl_NL.yaml` and `i18n.yaml` in `/data/i18n`, with
`SKIP_REPLACE_I18N=1` so that a restart does not overwrite them. Live: with Dutch added to
`i18n.yaml`, the setting is kept. These are data files, not a change to Answer. Translating
roughly 1,450 texts, many of them for administrators only, is work the handoff does not list.
"Best answer" is fixed English text in the source and can only be replaced with CSS.

### SSO does not mean Overheid

D8 gives every SSO user the label "Overheid". The `ronl` realm also holds citizens (role
`citizen`, sign-in with DigiD and eIDAS) and companies (`organisation_type` = `commercial`). A
citizen's account has `organisation_type` = `municipality`, so that claim is not enough either.

**Proposed rule:** no access through SSO with role `citizen`; "Overheid" only for
`municipality`, `province` and `national`; all others "Extern".

### The forum client must never receive a BSN

The existing client `ronl-business-api` has a mapper for `bsn`. The official connector stores
everything it receives. The forum needs a **client of its own**, with only the mappers it uses.
Do not copy the existing client.

### The first registration fails on PostgreSQL

Live: the first registration on a new installation gives a "database error", and the second
works. The installer creates the administrator with a fixed id 1 and does not move the counter
(`internal/migrations/init.go`), so the first new user collides with it.

**Consequence:** correct the counter once after installation, as a step in the installation
script. Worth reporting to Answer.

### The unattended installer cannot use TLS

Installation through environment variables always writes `sslmode=disable`
(`internal/install/install_from_env.go`). Azure Database for PostgreSQL requires TLS by default.

**Consequence:** on Azure we supply `config.yaml` ourselves, with `sslmode=require` or stricter.

### Settings to change before going live

- Avatars come from `www.gravatar.com` by default, which sends every reader's IP address and a
  hash of email addresses to a third party. Set the default avatar to `system`.
- The API documentation at `/swagger/` is public by default. Switch it off in `config.yaml`.
- The official container runs as root. Solved in phase 1: ours runs as an ordinary user.

## Plugins

| Need | Official plugin | Our own code |
| --- | --- | --- |
| P1 Organisation login | `connector-basic` as the starting point | Connector with role check, minimal claims and refresh |
| P2 User label | none | Yes: endpoint and page script |
| P3 Catalogue link | none; `embed-basic` as an example | Yes: button, dialog, rendering, cached lookup |
| P4 Official answer | none | Yes, for options A and B; shares its base with P2 |
| P5 Code highlighting | `render-markdown-codehighlight` | Turtle and SPARQL are not in highlight.js: accept plain text, or add both languages |

Plugins are compiled in, so we build our own image. The official build script takes plugins at
`@latest` (`script/plugin_list`); ours must pin a version for each.

## The video plugin

Checked on 29 December 2026 with `plugins/video-embed`, on a local stack and on production.

- **`useRender` works as V4 says.** Type `render` is enough: Answer calls the hook for questions, answers
  and the preview in the editor. It hands over the element only once, and React writes the text again
  after a change, so the plugin watches the element.
- **A plugin does not need its own `package.json`.** Without one, Answer's lock file stays valid. So the
  image does not use Answer's `answer build`, which takes the newest version of every dependency. It puts
  the plugin in Answer's own source and builds that with its lock files.
- **Only what we compile is there.** The official image has four plugins (captcha, connector, quick links,
  reviewer). All were off on production, and ours no longer has them. The connector is the starting point
  for P1.
- **The setting reaches the browser through our own endpoint,** `/answer/api/v1/video-embed/config`. The
  endpoint that Answer has for render plugins returns only the name of a theme.

### One line of Answer is changed

Answer 2.0.4 sends a Content-Security-Policy that is fixed in the code
(`internal/base/middleware/header.go`). It has no `media-src`, so the browser blocks video and subtitles
from another host. No setting or plugin can change it.

**Decided on 29 December 2026:** the build adds `media-src` with our storage to that one line, and stops if
the line is no longer the same. This is the only exception to "no fork". The alternatives were a proxy in
front of Answer, or sending all video through the forum's own small server. `connect-src` did not have to
change, because subtitles fall under `media-src`. Worth proposing to Answer as a setting.

### What was checked

| Check | Result |
| --- | --- |
| Which links become a player | 20 tests, in the image build |
| The 19 threads on production | Right tags, one accepted answer, a link that becomes a player |
| Without JavaScript | Links to the video and the subtitles, in the page from the server |
| Files | All 19 videos allow seeking; the forum may load the subtitles |
| Azure and seeking | Needs `defaultServiceVersion` on the storage account; without it, Azure does not say that seeking is possible |
| Playing | Confirmed by hand on production: the video plays and seeks, with Dutch subtitles |
| Keyboard and screen reader | Confirmed by hand |
| Privacy | No third party: the videos come from our own storage on Azure in West Europe, without logging of visitors. `theme/privacy.html` stays true |

## Hosting on Azure

The handoff assumes AKS. What is there now (read only, nothing was changed):

- `open-regels-prod-weu-aks-01` (subscription C1427) runs; the `regels` cluster
  (subscription C1380) is stopped.
- The RONL Business API and the Linked Data Explorer back end run on App Service with
  PostgreSQL Flexible Server, in C1380.

Answer needs one container, a PostgreSQL database and a persistent `/data` folder for uploads
and settings. It should run as a single instance, because its cache is a local file.

| Option | For | Against |
| --- | --- | --- |
| **A. App Service with a container** | Same way of working as the existing back ends; TLS and restarts included | `/data` must be on Azure Files; the speed is not tested |
| B. Existing AKS cluster | As in the handoff; Answer has a Helm chart | Ingress, certificates and upgrades to manage for one container, on a production cluster |
| C. VM with Docker Compose | Same set-up as locally | A server to patch |

**Decided on 28 December 2026: A**, with Azure Database for PostgreSQL, at
`community.open-regels.nl`. Only production for now; an acceptance environment is a later choice.

A path such as `/community` is possible, but the path is fixed when the image is built, and
open-regels.nl would have to forward it. A subdomain is simpler.

## Open questions and what they block

| Question | Blocks | Proposal |
| --- | --- | --- |
| Q2 Official answer | Phase 4 | Option A |
| Q3 Catalogue API | Phase 3, the real connection | Start with a mock |
| Q4 Email domains | Phase 2 | No block (option A) |
| Q6 Seed content and moderators | Going live | None |
| Q7 Members of Team IOU | Phase 2 | A new realm role `forum-platformteam` |
| New: who may log in through SSO | Phase 2 | The rule under "SSO does not mean Overheid" |
| New: who reviews the Dutch texts | Going live | A Dutch-speaking editor |
| New: texts for privacy, accessibility and reporting a vulnerability | Going live | None |

## Phase 1: differences from the design

The topics are not the eight of the handoff. The list in `theme/topics.json` was decided on
28 December 2026 (Q1).

There is no open-regels.nl website. The forum therefore stands on its own: no main menu, the title
"Community" instead of "Regelbeheer", and no link to a main site (decided on 28 December 2026; replaces
D5 and D6 where they assume one site).

| Screen | Difference | Why |
| --- | --- | --- |
| All | The menu also has "Badges", and icons | Part of Answer's own navigation, which we restyle (V1) |
| All | Noto Sans comes from our own server | Google Fonts would receive the IP address of every reader |
| All | Links to accessibility and vulnerability reporting are missing | There are no texts yet |
| All | The community bar is a darker grey, the focus outline has a dark ring around the yellow, and form fields have a darker border | The yellow `#ffb612` is 1.8:1 on white, and WCAG 2.1 (1.4.11) asks for 3:1 |
| Vragen | Author and time are above the title, not below | Moving them with CSS makes the keyboard order differ from what one sees |
| Vragen | No topic chips above the list; the topics are in the sidebar, without counts | The page has no slot there, and the sidebar is fixed HTML |
| Vragen | "Score" is under "Meer" | Answer shows four sort buttons |
| Beheer | The administration keeps Answer's own menu on the left | The horizontal bar is for the public menu only |
| Vraag | Votes are below the text, not beside it | Answer's markup |
| Vraag | The label "Best answer" is English | Fixed text in Answer |
| Vraag stellen | One field for topic and extra tags; no sidebar | V3 |
| Onderwerpen | Topics and other tags in one list; topics have a blue top edge | Answer sorts them together |
| Gebruikers | No filter | V7 |
| Inloggen | One column, without the explanation for government staff | Follows with the login in phase 2 |

The Dutch covers everything that readers and authors see. The administration screens, the descriptions
of badges and the screen for personal access tokens are still in English.

Phase 1 needs no official plugin, so the image adds only files to the official one. The local Keycloak
is the one of `ronl-business-api`, not a second one in this repository.
