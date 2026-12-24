# NanoDive

Tell your iPhone what to do, and watch it happen. For **iOS 18 and later**, including iPhones without a
Dynamic Island. NanoDive joins two apps: [OmniDive](https://github.com/dragonemprorx90/omnidive), a modified
[Stardive](https://github.com/DanielOu1208/stardive), and the live call of
[Skydive for iOS](https://github.com/JuanQuenga/skydive-ios), which itself needs iOS 27. It is experimental,
and not made or endorsed by the authors of either, nor by OpenAI, Anthropic or Apple.

| | Claude (the usual way) | ChatGPT Live (optional) |
|---|---|---|
| Hears you | as text, from Apple Speech on the iPhone or your own server | directly, in one open call |
| Sees | a list of every button, and a picture | the screen as video; NanoDive corrects near misses with the button list |
| Needs | a Claude API key | a ChatGPT plan with Skydive |
| Pays | per use | from that plan's allowance |

Both open any app by name, type in any language, know what you told and taught Musa, and count down three
seconds before anything that sends, posts, pays or deletes. If Live isn't available or drops out, Claude carries on
in the same session. **Settings › Speed** shows where the seconds go with each.

**About Live.** It uses an address OpenAI has not published. It can stop working any day, and OpenAI could limit
an account that uses it. While a session runs, the microphone and the whole screen, notifications included, go to OpenAI.

**The guide.** `App/ios18.json` holds 159 short pages about iOS 18 and popular apps, researched from Apple's and the
apps' own help pages. Claude gets the one to three pages that fit a request. `tools/guide.py` builds the file.

OmniDive is the same app under its own name and icon: `tools/omnidive.sh` brings every change there.

## Install with SideStore

1. In SideStore, open **Sources**, tap **+** and paste:
   `https://raw.githubusercontent.com/dragonemprorx90/nanodive/main/apps.json`
2. Install **NanoDive**. New versions then show up in SideStore as updates.
3. Install the runner, which does the tapping: [iCTRLUITests-Runner.ipa](https://github.com/DanielOu1208/stardive/releases/latest/download/iCTRLUITests-Runner.ipa)
   from Stardive's release. It is the one OmniDive uses. It needs the Developer Disk Image, mounted again after every
   restart; [iCTRL's guide](vendor/iCTRL/README.md) explains how.
4. Add your key in NanoDive's Settings, or sign in to ChatGPT for Live.

With a free Apple account, SideStore keeps three apps active at a time, itself included.

Use it only on your own phone. It can tap, type and send as you.

## Build, test and release

`swift test` in each folder of `Core` runs the tests; `Core/LiveCall` makes a real WebRTC call between two ends on
the Mac. [Stardive's README](docs/STARDIVE.md) covers building from source.
`tools/release.sh 1.0.1 "What changed"` builds the IPA and updates `apps.json`; add `--publish` to release it.

## License

[Apache License 2.0](LICENSE), see [NOTICE](NOTICE). WebRTC has [its own](docs/WebRTC-LICENSE.txt). The eye designs
follow Naruto, which belongs to its owners; this is an unofficial fan project.
