#!/usr/bin/env python3
"""Post the threads of the ALEF how-to videos. Safe to repeat.

Usage: scripts/seed-alef-videos.py <address of the videos> [base URL of the forum]

Makes one question per video, with the video as the accepted answer. A question that
exists stays as it is; if an earlier run stopped halfway, this one finishes it.

Reads FORUM_EMAIL and FORUM_PASSWORD, of the account that posts; the defaults are the
administrator of the local stack. The account must be allowed to make new tags, so it
is an administrator or a moderator, or has the reputation for it.
"""

import json
import os
import pathlib
import re
import sys
import urllib.error
import urllib.parse
import urllib.request

SEED = pathlib.Path(__file__).resolve().parent.parent / "docs/alef-videos-handoff/seed/alef-video-threads.json"
API = "/answer/api/v1"
PAGE = 50
ACCEPTED = 2  # Answer's number for it


def call(base, method, path, body=None, token=None):
    request = urllib.request.Request(base + API + path, method=method)
    request.add_header("Content-Type", "application/json")
    request.add_header("Accept-Language", "nl_NL")
    if token:
        request.add_header("Authorization", token)
    data = json.dumps(body).encode() if body is not None else None
    try:
        # main() checks the scheme, so file:// and the like cannot get here.
        # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected
        with urllib.request.urlopen(request, data, timeout=30) as response:
            return json.load(response)["data"]
    except urllib.error.HTTPError as error:
        sys.exit(f"{method} {path} failed: {error.code} {error.read().decode(errors='replace')}")
    except urllib.error.URLError as error:
        sys.exit(f"{base} does not answer: {error.reason}")


def existing_questions(base, token):
    """All questions with the tag of the videos, by title."""
    found, page = {}, 1
    while True:
        result = call(base, "GET", f"/question/page?tag=alef&order=newest&page={page}&page_size={PAGE}", token=token)
        questions = result["list"] or []
        found.update({question["title"]: question["id"] for question in questions})
        if page * PAGE >= result["count"] or not questions:
            return found
        page += 1


def answer_text(thread, videos):
    # The plugin makes a player of a paragraph that is only a link, and gives the player
    # the text of that link as its name. The text for readers without JavaScript is the same.
    link = f"[Video: {thread['title']} ({thread['duration']} min)]({{{{VIDEO_BASE}}}}/{thread['file']})"
    text, count = re.subn(r"^\*\*Video \(.*$", lambda _: link, thread["answer"], flags=re.MULTILINE)
    if count != 1:
        sys.exit(f"{thread['title']}: expected one line with the video, found {count}")
    text = text.replace("{{VIDEO_BASE}}", videos)
    if "{{" in text:
        sys.exit(f"{thread['title']}: the answer still has something to fill in")
    return text


def main():
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    videos = sys.argv[1].rstrip("/")
    base = (sys.argv[2] if len(sys.argv) > 2 else "http://localhost:9080").rstrip("/")
    for address in (videos, base):
        if urllib.parse.urlsplit(address).scheme not in ("http", "https"):
            sys.exit(f"{address} must start with http:// or https://")
    if not SEED.exists():
        sys.exit(f"{SEED} is missing: it is input that is not in git")
    threads = json.loads(SEED.read_text(encoding="utf-8"))
    answers = [answer_text(thread, videos) for thread in threads]  # all of them, before posting anything

    user = call(base, "POST", "/user/login/email", {
        "e_mail": os.environ.get("FORUM_EMAIL", "beheerder@example.org"),
        "pass": os.environ.get("FORUM_PASSWORD", "local-only-admin"),
    })
    token, name = user["access_token"], user["username"]
    print(f"Posting as {user['display_name']} on {base}")

    # Without the plugin, the readers would see a link instead of a player.
    if not any(plugin["slug_name"] == "video_embed" and plugin["enabled"]
               for plugin in call(base, "GET", "/plugin/status")):
        sys.exit("The plugin \"Video's\" is off. Switch it on first, in the administration")
    setting = call(base, "GET", "/video-embed/config")["video_base"]
    if setting != videos:
        sys.exit(f"The plugin \"Video's\" has the address {setting or '(none)'}, not {videos}")

    existing = existing_questions(base, token)
    counts = {"created": 0, "finished": 0, "skipped": 0}
    for thread, answer in zip(threads, answers):
        question, result = existing.get(thread["title"]), "skipped"
        if question is None:
            question = call(base, "POST", "/question", {
                "title": thread["title"], "content": thread["question"],
                "tags": [{"slug_name": tag, "display_name": tag} for tag in thread["tags"]]}, token)["id"]
            result = "created"
        elif call(base, "GET", f"/question/info?id={question}", token=token)["user_info"]["username"] != name:
            counts[result] += 1
            print(f"skipped, someone else's: {base}/questions/{question}  {thread['title']}")
            continue

        page = call(base, "GET", f"/answer/page?question_id={question}&order=default&page=1&page_size={PAGE}", token=token)
        given = page["list"] or []
        if not any(item["accepted"] == ACCEPTED for item in given):
            ours = next((item["id"] for item in given if item["user_info"]["username"] == name), None)
            if ours is None:
                ours = call(base, "POST", "/answer", {"question_id": question, "content": answer}, token)["info"]["id"]
            call(base, "POST", "/answer/acceptance", {"question_id": question, "answer_id": ours}, token)
            result = "created" if result == "created" else "finished"
        counts[result] += 1
        print(f"{result}: {base}/questions/{question}  {thread['title']}", flush=True)
    print(", ".join(f"{count} {word}" for word, count in counts.items()))


if __name__ == "__main__":
    main()
