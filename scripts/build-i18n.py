#!/usr/bin/env python3
"""Make Answer's language files for the forum.

Usage: scripts/build-i18n.py <i18n folder of Answer> <output folder>

Writes nl_NL.yaml: English, then Answer's own Dutch, then i18n/nl_NL.*.yaml, so a
text without translation shows in English and never as a key. Also writes i18n.yaml
with Dutch in the list of languages: without it, saving the interface settings
switches the forum to English.

BUILD_SHA and BUILD_RUN in the environment say which build this is. They go into the
language file, because Answer reads that into memory: the forum then reports the build that
answers. A file under /data/uploads would not do, since an old and a new container share it.
"""

import os
import pathlib
import re
import sys

import yaml

OURS = pathlib.Path(__file__).resolve().parent.parent / "i18n"
PLACEHOLDER = re.compile(r"\{\{\s*\.?(\w+)\s*\}\}")
TAG = re.compile(r"</?\w+")
# Texts that Answer shows but forgot to put in its language files.
FORGOTTEN = {"ui.settings.profile.avatar.text": "You can upload your image."}
# Words that Dutch does not have. An English text in Answer's Dutch file is outdated.
ENGLISH = re.compile(r"\b(the|you|your|this|that|are|has|have|been|cannot|with|from|must|new|not)\b", re.I)
# Not translated on purpose; see docs/verification.md.
UNTRANSLATED = ("ui.admin.", "ui.install.", "ui.nav_menus.", "ui.messages.", "backend.badge.",
                "backend.privilege.", "backend.error.", "backend.role.", "ui.settings.personal_access_tokens.",
                "ui.ai_assistant.", "ui.ai_translate.")


def load(path):
    # BaseLoader keeps every value a string. Otherwise a text such as Off becomes a
    # boolean, and Answer then rejects the whole file.
    return yaml.load(path.read_text(encoding="utf-8"), Loader=yaml.BaseLoader)


def flat(node, prefix=""):
    texts = {}
    for key, value in node.items():
        path = f"{prefix}.{key}" if prefix else str(key)
        if isinstance(value, dict):
            texts.update(flat(value, path))
        else:
            texts[path] = value
    return texts


def nested(texts):
    root = {}
    for path, value in texts.items():
        *parents, last = path.split(".")
        node = root
        for key in parents:
            node = node.setdefault(key, {})
        node[last] = value
    return root


def main():
    source, target = map(pathlib.Path, sys.argv[1:3])
    english = {**flat(load(source / "en_US.yaml")), **FORGOTTEN}
    ours, errors = {}, []
    for path in sorted(OURS.glob("nl_NL.*.yaml")):
        for key, text in load(path).items():
            if key not in english:
                errors.append(f"{path.name}: {key} does not exist in Answer")
            elif sorted(PLACEHOLDER.findall(text)) != sorted(PLACEHOLDER.findall(str(english[key]))):
                errors.append(f"{path.name}: {key} has other placeholders than the English text")
            elif sorted(TAG.findall(text)) != sorted(TAG.findall(str(english[key]))):
                errors.append(f"{path.name}: {key} has other HTML tags than the English text")
            elif key in ours:
                errors.append(f"{path.name}: {key} is translated twice")
            ours[key] = text
    if errors:
        sys.exit("\n".join(errors))

    # Only keys that English has: Answer's Dutch file also holds outdated ones.
    answers = {k: v for k, v in flat(load(source / "nl_NL.yaml")).items() if k in english and v}
    merged = {**english, **answers, **ours}
    left = [key for key, text in merged.items()
            if ENGLISH.search(text) and not key.startswith(UNTRANSLATED)]
    if left:
        sys.exit("Still in English:\n" + "\n".join(f"{key}: {merged[key]}" for key in left))
    sha, run = os.environ.get("BUILD_SHA", "local"), os.environ.get("BUILD_RUN", "")
    line = f"build {sha[:7]} · #{run}" if sha != "local" and run else "lokale build"
    merged["ui.footer.build_on"] += f" · {line}"
    merged.update({"ui.forum_build": sha, "ui.forum_run": run})
    languages = yaml.safe_load((source / "i18n.yaml").read_text(encoding="utf-8"))
    options = [o for o in languages["language_options"] if o["value"] != "nl_NL"]
    done = sum(merged[key] != text for key, text in english.items())
    options.append({"label": "Nederlands", "value": "nl_NL", "progress": 100 * done // len(english)})
    languages["language_options"] = options

    target.mkdir(parents=True, exist_ok=True)
    for name, content in (("nl_NL.yaml", nested(merged)), ("i18n.yaml", languages)):
        (target / name).write_text(yaml.safe_dump(content, allow_unicode=True, sort_keys=False, width=1000),
                                   encoding="utf-8")
    print(f"ok: {len(ours)} texts of our own, {done} of {len(english)} differ from English")


if __name__ == "__main__":
    main()
