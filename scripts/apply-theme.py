#!/usr/bin/env python3
"""Apply theme/ to a running forum through Answer's admin API. Safe to repeat.

Usage: scripts/apply-theme.py [base URL]

Reads FORUM_ADMIN_EMAIL and FORUM_ADMIN_PASSWORD; the defaults are those of the
local stack. Existing tags keep the description they have in the forum. Sets up the
mail server too when FORUM_SMTP_HOST is set, with FORUM_SMTP_USERNAME,
FORUM_SMTP_PASSWORD and FORUM_SMTP_FROM.
"""

import html
import json
import os
import pathlib
import sys
import urllib.error
import urllib.parse
import urllib.request

THEME = pathlib.Path(__file__).resolve().parent.parent / "theme"
BASE = (sys.argv[1] if len(sys.argv) > 1 else "http://localhost:9080").rstrip("/")
API = "/answer/api/v1"
ADMIN = "/answer/admin/api"
MAX_FIELD = 65536  # Answer refuses longer custom HTML and CSS

# Both appear in link previews, and the name also in titles and e-mails.
NAME = "Open Regels Community"
DESCRIPTION = ("Stel vragen en deel kennis over regels van de overheid: van wet naar uitvoerbare regels. "
               "Over ALEF, RegelSpraak, FLINT, CPSV-AP, CPRMV, DMN en meer.")
# Services that fetch a page once, to show a preview of a link that someone shares.
PREVIEW_BOTS = ("LinkedInBot", "Twitterbot", "facebookexternalhit", "WhatsApp", "Slackbot",
                "Slackbot-LinkExpanding", "Discordbot", "TelegramBot", "SkypeUriPreview", "Mastodon")


def call(method, path, body=None, token=None):
    if urllib.parse.urlsplit(BASE).scheme not in ("http", "https"):
        sys.exit("The base URL must start with http:// or https://")
    request = urllib.request.Request(BASE + path, method=method)
    request.add_header("Content-Type", "application/json")
    if token:
        request.add_header("Authorization", token)
    data = json.dumps(body).encode() if body is not None else None
    try:
        # The scheme is checked above, so file:// and the like cannot get here.
        # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected
        with urllib.request.urlopen(request, data, timeout=15) as response:
            return json.load(response)["data"]
    except urllib.error.HTTPError as error:
        sys.exit(f"{method} {path} failed: {error.code} {error.read().decode(errors='replace')}")


def read(name):
    text = (THEME / name).read_text(encoding="utf-8")
    if len(text) > MAX_FIELD:
        sys.exit(f"theme/{name} is longer than {MAX_FIELD} characters")
    return text


def main():
    token = call("POST", API + "/user/login/email", {
        "e_mail": os.environ.get("FORUM_ADMIN_EMAIL", "beheerder@example.org"),
        "pass": os.environ.get("FORUM_ADMIN_PASSWORD", "local-only-admin"),
    })["access_token"]

    topics = json.loads(read("topics.json"))
    links = "\n".join(f'<li><a href="/tags/{t["slug_name"]}">{html.escape(t["display_name"])}</a></li>'
                      for t in topics)
    sidebar = read("sidebar.html").replace("<!-- topics.json -->", links)

    custom = call("GET", ADMIN + "/siteinfo/custom-css-html", token=token)
    custom.update(custom_css=read("custom.css"), custom_header=read("header.html"),
                  custom_footer=read("footer.html"), custom_sidebar=sidebar)
    call("PUT", ADMIN + "/siteinfo/custom-css-html", custom, token)
    print("ok: header, footer, sidebar and styles")

    general = call("GET", ADMIN + "/siteinfo/general", token=token)
    general.update(name=NAME, description=DESCRIPTION)
    call("PUT", ADMIN + "/siteinfo/general", general, token)
    print("ok: name and description")

    theme = call("GET", ADMIN + "/siteinfo/theme", token=token)
    settings = theme["theme_config"].setdefault(theme["theme"], {})
    settings.update(navbar_style="#e2e8f0", primary_color="#01689b")
    call("PUT", ADMIN + "/siteinfo/theme", {
        "theme": theme["theme"], "theme_config": theme["theme_config"],
        "color_scheme": "light", "layout": "Full-width"}, token)
    print("ok: colours")

    branding = call("GET", ADMIN + "/siteinfo/branding", token=token)
    # The image puts this file in place, see build/entrypoint.sh.
    # A full URL, because Answer also uses it in link previews on other sites.
    icon = general["site_url"] + "/uploads/branding/open-regels.png"
    branding.update(favicon=icon, square_icon=icon)
    call("PUT", ADMIN + "/siteinfo/branding", branding, token)
    print("ok: icon in the browser tab")

    slugs = ",".join(topic["slug_name"] for topic in topics)
    found = call("GET", f"{API}/tags?tags={urllib.parse.quote(slugs)}", token=token) or []
    existing = {tag["slug_name"] for tag in found}
    for topic in topics:
        if topic["slug_name"] not in existing:
            call("POST", API + "/tag", {
                "slug_name": topic["slug_name"], "display_name": topic["display_name"],
                "original_text": topic["description"]}, token)
    tags = call("GET", ADMIN + "/siteinfo/tag", token=token)
    call("PUT", ADMIN + "/siteinfo/tag", {
        "recommend_tags": [{"slug_name": t["slug_name"], "display_name": t["display_name"]}
                           for t in topics],
        "reserved_tags": tags.get("reserved_tags") or [], "required_tag": True}, token)
    print(f"ok: {len(topics)} topics, {len(topics) - len(existing)} new, one required")

    policies = call("GET", ADMIN + "/siteinfo/polices", token=token)  # Answer's spelling
    rules = read("rules.html")
    policies.update(terms_of_service_original_text=rules, terms_of_service_parsed_text=rules)
    privacy = read("privacy.html")
    if "[" in privacy:
        print("skipped: the privacy text still has [blanks]")
    else:
        policies.update(privacy_policy_original_text=privacy, privacy_policy_parsed_text=privacy)
    call("PUT", ADMIN + "/siteinfo/polices", policies, token)
    print("ok: community rules")

    # Until the launch, together with the notice in header.html.
    seo = call("GET", ADMIN + "/siteinfo/seo", token=token)
    seo["robots"] = ("".join(f"User-agent: {bot}\n" for bot in PREVIEW_BOTS) + "Allow: /\n\n"
                     "User-agent: *\nDisallow: /\n")
    call("PUT", ADMIN + "/siteinfo/seo", seo, token)
    print("ok: closed to search engines, open to link previews")

    call("PUT", ADMIN + "/siteinfo/users-settings",
         {"default_avatar": "system", "gravatar_base_url": ""}, token)
    print("ok: no avatars from Gravatar")

    if os.environ.get("FORUM_SMTP_HOST"):
        call("PUT", ADMIN + "/setting/smtp", {
            "from_email": os.environ["FORUM_SMTP_FROM"], "from_name": NAME,
            "smtp_host": os.environ["FORUM_SMTP_HOST"], "smtp_port": 465, "encryption": "SSL",
            "smtp_username": os.environ["FORUM_SMTP_USERNAME"],
            "smtp_password": os.environ["FORUM_SMTP_PASSWORD"],
            "smtp_authentication": True}, token)
        print("ok: mail server")
    else:
        smtp = call("GET", ADMIN + "/setting/smtp", token=token)
        if smtp["smtp_host"] and smtp["from_name"] != NAME:
            # The password comes back as asterisks, and Answer then keeps the one it has.
            call("PUT", ADMIN + "/setting/smtp", {**smtp, "from_name": NAME}, token)
            print("ok: name of the sender")


if __name__ == "__main__":
    main()
