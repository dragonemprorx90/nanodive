"""Puts the researched pages about iOS into App/ios18.json: guide.py FOLDER_OF_PAGES"""
import json, pathlib, re, sys

# Said for too many other reasons to point at a page.
TOO_COMMON = {"what is", "time", "date", "text", "share", "call", "message", "search for", "look up", "chat with", "watch"}
# How people ask for these, found by testing real sentences.
ALSO = {
    "whatsapp-mute-pin-archive": ["mute", "mute group", "archive"],
    "whatsapp-calls": ["on whatsapp call", "call whatsapp", "ring on whatsapp"],
    "general-about-update-storage": ["storage", "space left", "storage left"],
    "shortcuts-automation-manage": ["automation that run", "automation every"],
    "messages-send": ["text in message", "text mother", "text father", "text brother", "text sister"],
    "whatsapp-send-text-voice": ["message whatsapp", "whatsapp message"],
}
out, seen, words = [], set(), 0
for file in sorted(pathlib.Path(sys.argv[1]).glob("[0-9]*.json")):
    for page in json.loads(file.read_text()):
        text = re.sub(r"\s*\n\s*", "\n", page["text"].strip())
        assert page["id"] not in seen, page["id"]
        assert 200 < len(text) < 2600, (page["id"], len(text))
        assert page["keywords"] and all(isinstance(word, str) for word in page["keywords"]), page["id"]
        seen.add(page["id"])
        if page["confidence"] == "low":
            text = "(Not confirmed: check every step on the screen.) " + text
        out.append({"id": page["id"], "keywords": sorted({word.lower().strip() for word in page["keywords"] + ALSO.get(page["id"], [])} - TOO_COMMON), "apps": page["apps"], "text": text})
        words += len(text.split())
pathlib.Path("App/ios18.json").write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n")
print(len(out), "pages,", words, "words")
