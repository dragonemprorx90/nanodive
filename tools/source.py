"""Adds a built IPA to apps.json, the SideStore source: source.py IPA APP REPO NOTES"""
import datetime, hashlib, json, os, pathlib, plistlib, sys

ipa, app, repo, notes = sys.argv[1:]
info = plistlib.loads(pathlib.Path(app, "Info.plist").read_bytes())
version, raw = info["CFBundleShortVersionString"], f"https://raw.githubusercontent.com/{repo}/main"
path = pathlib.Path("apps.json")
old = json.loads(path.read_text())["apps"][0]["versions"] if path.exists() else []
new = {
    "version": version,
    "buildVersion": info["CFBundleVersion"],
    "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "localizedDescription": notes,
    "downloadURL": f"https://github.com/{repo}/releases/download/v{version}/NanoDive.ipa",
    "size": os.path.getsize(ipa),
    "sha256": hashlib.sha256(pathlib.Path(ipa).read_bytes()).hexdigest(),
    "minOSVersion": info["MinimumOSVersion"],
}
path.write_text(json.dumps({
    "name": "NanoDive",
    "identifier": info["CFBundleIdentifier"] + ".source",
    "sourceURL": f"{raw}/apps.json",
    "website": f"https://github.com/{repo}",
    "iconURL": f"{raw}/docs/images/nanodive.png",
    "tintColor": "73CCFF",
    "apps": [{
        "name": "NanoDive",
        "bundleIdentifier": info["CFBundleIdentifier"],
        "developerName": repo.split("/")[0],
        "subtitle": "Control your iPhone by voice",
        "localizedDescription": "Tell your iPhone what to do, and watch it happen. OmniDive's Claude engine and the live call of Skydive for iOS in one app, for iOS 18.\n\n"
        "It also needs the iCTRL runner app, which does the tapping: see the website for how to set it up.",
        "iconURL": f"{raw}/docs/images/nanodive.png",
        "tintColor": "73CCFF",
        "category": "utilities",
        "versions": [new] + [v for v in old if v["version"] != version],  # newest first
        "appPermissions": {
            "entitlements": [],
            "privacy": {k: v for k, v in info.items() if k.endswith("UsageDescription")},
        },
    }],
    "news": [],
}, indent=2, ensure_ascii=False) + "\n")
