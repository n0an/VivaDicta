---
name: analyze-unrecognized-apps
description: Pull unrecognized host app bundle IDs from Google Analytics via gog, diff them against the mapping tables and add URL scheme mappings
disable-model-invocation: true
---

# Analyze Unrecognized Host Apps

> **Data source is changing (issue #408).** Firebase is removed from the app. Builds from that release on POST unrecognized bundle IDs to `https://vivadicta.com/api/unrecognized-host` (`DefaultAnalyticsService`) instead of logging to GA4, so GA only receives hits from older builds and will dry up. Step 2 below still describes the GA pipeline; point it at the new endpoint's storage once that exists.

**Last run:** 2026-12-26 (weekly batch, automated; Axiom + GA; stacked on the still-open weekly/2026-12-19 branch, which carries 2026-12-12 and 2026-12-05) - 20 unhandled bundle IDs in the 28-day window (71 IDs / 80 events overall), all singletons. Added 7 return-URL mappings (5 strong, 2 weaker) and 13 `knownNoSchemeHosts` entries; the Axiom-aware script reports "nothing new" afterwards. Scheme from the app's own source: KDE Connect `kdeconnect://` (KDE/kdeconnect-ios), Sill `sill://` (Saffsanity/sill iOSClient/Info.plist). AASA root or catch-all for the bundle: OkCupid, Practice Better (app.practicebetter.io), Todoist (`/app/?*`, mapped to /app/today). Weaker block: Roblox `roblox://` (vendor deep-link docs, AASA only /games/* and /share/*), Aviasales `/my` (AASA, no root path). noScheme: Google Antigravity, Lens browser, SMARTY and Roma (AASA without a root path), Quick Sticky Notes Pro, MediaMarkt DE, Gliwice GAMA, five IDs not on the App Store, and the Things 3 share extension.

**Previous run:** 2026-12-19 (weekly batch, automated; Axiom + GA; stacked on the still-open weekly/2026-12-12 branch, which already carries 2026-12-05) - 11 unhandled bundle IDs in the 28-day window (66 IDs / 75 events overall), all singletons. Added 8 return-URL mappings (7 strong, 1 weaker) and 3 `knownNoSchemeHosts` entries; the Axiom-aware script reports "nothing new" afterwards. Scheme from the app's own source: Hermex `hermes-agent://` (uzairansaruzi/hermex: Info.plist uses `$(HERMES_URL_SCHEME)`, the value lives in the pbxproj, not the xcconfig). AASA root or catch-all for the bundle: Douyin (`com.ss.iphone.ugc.Ame`, www.douyin.com `/`), Subito.it (origin answers 403 to bots, read via the Apple CDN copy at app-site-association.cdn-apple.com/a/v1/www.subito.it), TickTick (`/webapp*`), Steam Mobile, Finanzguru (app.finanzguru.de), Yandex Maps (maps.yandex.ru `*`). Weaker block: Free (Freebox) `/apps/freebox-mon-espace-abonne-mobile-app`, no root path. noScheme: Apple Passwords (no CFBundleURLTypes in public sources, no simulator runtime on the VPS to check), Email.cz (no AASA lists it), Trade Republic (AASA without a root path).

**Previous run:** 2026-12-12 (weekly batch, automated; Axiom + GA; stacked on the still-open weekly/2026-12-05 branch) - 19 unhandled bundle IDs in the 28-day window (72 IDs / 79 events overall), two with 2 events (Google Flow, Hvosty), the rest singletons. Added 10 return-URL mappings (8 strong, 2 weaker) and 9 `knownNoSchemeHosts` entries; the Axiom-aware script reports "nothing new" afterwards. Scheme from the app's own source: RustDesk `rustdesk://` (rustdesk/rustdesk flutter/ios/Runner/Info.plist), OpenWhispr `openwhispr://` (Expo scheme, OpenWhispr/openwhispr openwhispr-mobile/app.base.json). AASA root or catch-all for the bundle: Flipkart, Booking.com, YouTube Music, LineFerry, Base44 (`/apps`, matched on both team ids), Google Flow (labs.google `/flowapp`). Weaker block: Google Photos (`/link/gallery`, no root path in the AASA), Yahoo Mail `ymail://` (react-native-email-link iOS table). noScheme notes: Cue by Manus and Noema publish AASA files without a root path; Awesome Note 2 mentions a URL handler on the App Store but never names it. Note: `vivadicta-unrecognized.py --json` now takes an output path.

**Previous run:** 2026-12-05 (weekly batch, automated; Axiom + GA) - 19 unhandled bundle IDs in the 28-day window (66 IDs / 69 events overall), all singletons. Added 10 return-URL mappings (9 strong, 1 weaker) and 9 `knownNoSchemeHosts` entries; the script reports "nothing new" afterwards. Scheme from the app's own source: Bitwarden `bitwarden://` (bitwarden/ios Info.plist; `otpauth` is shared), Remodex `phodex://` (Emanuele-web04/remodex CodexMobile-Info.plist), Infinitary `infinitary://` (infinitary-labs/infinitary-apps ios/Infinitary/Info.plist), OpenBot.run `openbot://` (Expo scheme, nightly-labs/openbot apps/mobile/app.json). AASA root or catch-all for the bundle: Meta Business Suite (business.facebook.com), Google Tasks (tasks.google.com), DingTalk (h5.dingtalk.com `/*`), Xianyu (goofish.com, root file), Rutube (rutube.ru, root file). Weaker block: Yandex Mail `yandexmail://` (react-native-email-link iOS table). noScheme notes: Fitbit AASA covers /in-app/* only; Timelines AASA is webcredentials only; `co.anysphere.sand.share` is the Grok Bot share extension (bundle seen in cursor.com AASA).

**Previous run:** 2026-11-28 (weekly batch, automated; Axiom + GA) - 15 unhandled bundle IDs in the 28-day window (61 IDs / 62 events overall), all singletons. Added 6 return-URL mappings and 9 `knownNoSchemeHosts` entries; the script reports "nothing new" afterwards. Scheme from the app's own source: Brave Beta `brave-beta://` (`BRAVE_URL_SCHEME` in brave/brave-core `ios/brave-ios/App/Configuration/Beta.xcconfig`; the release build uses `brave`, Nightly `brave-nightly`), Yab `yab://` (`CFBundleURLSchemes` in yetanotherbrowser/yab `Phone/project.yml`). AASA catch-all or root for the bundle: Snapp (`app.snapp.taxi`), Amazon India (`www.amazon.in`, `/`), Dreamehome (`app.dreame.tech`), Wispr Flow (`wisprflow.ai`). noScheme notes: Sesame (`/mobile-app/*` deep links only, `/mobile-app/call` starts a call), Shopee Seller Center (`/universal-link/*`, `/uls/*`, `/dlink/*`), Sitly and Plenti (feature paths only); `com.apple.MobileSMS.MessagesNotificationExtension` (notification quick reply) went into the extensions block.

**Previous run:** 2026-11-21 (weekly batch, automated; Axiom + GA) - 18 unhandled bundle IDs in the 28-day window (65 IDs / 75 events overall), all singletons. Added 7 return-URL mappings and 11 `knownNoSchemeHosts` entries; the script reports "nothing new" afterwards. Scheme from the app's own source: OpenChamber `openchamber://` (packages/mobile/ios/App/App/Info.plist, Capacitor), Firefox Focus `firefox-focus://` (BLOCKZILLA_URL_SCHEME in focus-ios/Blockzilla.xcodeproj; Klar uses `firefox-klar`). AASA: Gathern (`/`), Thine AI (`/redirect`, documented as "opens Thine for installed app users"). Weaker block: Ulysses, UpNote, Infuse (vendor x-callback-url docs only). noScheme: Moodle (bare `moodlemobile://` hits the invalid-site error in urlschemes.ts handleCustomURL), Strava and Meta Ads Manager (AASA has only deep paths; home would pull the user out), Goodnotes, GroupMe, Mammouth, SF311, AgentSpaces, Freedom SuperApp, plus the Photos picker sheet and the call screen.

**Previous run:** 2026-11-14 (weekly batch, automated; Axiom + GA) - 13 unhandled bundle IDs in the 28-day window (68 IDs / 102 events overall), all singletons. Added 6 return-URL mappings and 7 `knownNoSchemeHosts` entries; the script reports "nothing new" afterwards. Scheme from the app's own source: Home Assistant `homeassistant://` (Info.plist `${ENV_URL_HANDLER}`, set in `HomeAssistant.xcodeproj` of home-assistant/iOS; the xcconfig files do not carry it), Hermes Redde `redde://` (project.yml in goosehouse-llc/redde; `echo` is too generic). AASA: Shopee SG and ID (`*` and `/`), ZnanyLekarz (`/*`, served at the root, not /.well-known). Weaker block: Apple Weather `weather://` (Stack Overflow, not read from the binary). noScheme: Claude Duet (claude.ai AASA has only magic-link/duet-invite paths for com.anthropic.aibo), Wallet's PassbookUIService sheet, Supremacy WW3, Willow, eduVULCAN, Luxy, a `local.` dev build. GitHub REST search hit the rate limit again after ~10 queries; raw.githubusercontent.com does not count against it.

**Previous run:** 2026-11-07 (weekly batch, automated; Axiom + GA) - 14 unhandled bundle IDs in the 28-day window (84 IDs / 149 events overall). Added 5 return-URL mappings and 9 `knownNoSchemeHosts` entries; the script reports "nothing new" afterwards. Scheme from the app's own source: Proton Mail `protonmail://` (`CFBundleURLSchemes` in ProtonMail/ios-mail `project.yml`; `mailto` is shared), Orchestrator.Inc `aomobile://` (Expo `scheme` in OrchestratorInc/agent-orchestrator `packages/mobile/app.json`). Weaker block: Asana `asana://` (the IPA's Info.plist quoted on Stack Overflow; the AASA root `/` is Home and would leave the task), Webex `webexteams://` (help.webex.com protocol article, action forms only), Edge `microsoft-edge://` (community only). noScheme: Hermes Conduit registers `conduit://`, already claimed by `app.cogwheel.conduit` (shared-scheme rule); Doubao, Remio, Xbox and Clank World have AASAs without a root path; Spokenly, MiniMax Code and Kagi Assistant have no AASA for the bundle and no public source (bmikaili/kagi-assistant-ios is a third-party client); a third-party VivaDicta build. GitHub code search rate-limited after 10 queries again: the contents and git/trees APIs did the rest.

Previous run 2026-10-31 (weekly batch, automated; Axiom + GA) - 19 unhandled bundle IDs in the 28-day window (93 IDs / 199 events overall). Added 5 return-URL mappings and 14 `knownNoSchemeHosts` entries; the script reports "nothing new" afterwards. Scheme from the app's own source: FlowDown `flowdown://` (`Info-iOS.plist`, bundle id in `Configuration/Base.xcconfig`, Lakr233/FlowDown), HerdrChat `herdrchat://` (Expo `scheme` in cobanov/herdrchat `app.json`). AASA path `/` for the bundle: Yandex Go (`go.yandex`), Kleinanzeigen (`www.kleinanzeigen.de`), Douyin (`www.douyin.com`). noScheme notes: Glue has an AASA catch-all on `app.glue.ai`, but the root is the inbox (same call as Superhuman); DrugVokrug (`com.mocomediallc.fastfriend`) shares its `drugvokrug.ru` AASA root with two sibling apps; Atomic Chat's open repo carries only the desktop build (`chat.atomic.app`), not the iOS bundle id.

Previous run 2026-10-24 (weekly GA batch, automated) - 20 unhandled bundle IDs in the 28-day window (104 IDs / 243 events overall). Added 8 return-URL mappings and 12 `knownNoSchemeHosts` entries; the script reports "nothing new" afterwards. Scheme from the app's own source: Element Classic `element://` (`APPLICATION_SCHEME` in `Config/AppIdentifiers.xcconfig`; NOT `matrix://`, shared with other Matrix clients; Element X registers only its bundle id and `matrix`). AASA at the root: BlaBlaCar (`www.blablacar.fr`, `/` with only `NOT /login`), Walmart (`www.walmart.com`, component `/`), leboncoin (`www.leboncoin.fr`; FR store only, a US itunes lookup returns nothing). Weaker block: Craft `craftdocs://`, Trello `trello://`, Orion `orion://` (vendor docs show only action forms), Zulip `zulip://` (zulip-flutter Info.plist, but only `zulip://login` is handled). noScheme: Alipay (no primary source for the bare scheme, AASA covers redirector paths only), DuckDuckGo (every own scheme is an action, the catch-all root is a new search), WHOOP (no root, `/home` would leave the chat), Slack for EMM (`/app/open` shared with the main Slack app), QRbot (x-callback actions only), Spine, LiberaGPT (no AASA), Noteful, Google AI Edge Gallery, gitdo (not on the store), Voice Memos, and a team-suffixed VivaDicta build. GitHub code search still rate-limits at 10 requests a minute: the contents API (`gh api repos/<o>/<r>/contents/<path>`) is the fallback.

Previous run 2026-10-17 (weekly GA batch, automated) - 24 unhandled bundle IDs in the 28-day window (113 IDs / 292 events overall; 20 `new`, 2 `apple-new`, 2 variants). Added 12 return-URL mappings and 12 `knownNoSchemeHosts` entries; the script reports "nothing new" afterwards. Scheme from the app's own source: Unwatched `unwatched://`, Nagram `nagram://` (NOT `tg://`), Cherry Studio `cherrystudio://` (Expo `scheme` with an empty suffix in production), Heeler `heeler://`. AASA at the root or a catch-all: Wildberries (`www.wildberries.ru`; the bare host has no file on Apple's CDN), AliExpress (`www.aliexpress.com`, file served at the root, `/.well-known/` returns HTML), Luma (`luma.com`, `/*` with exclusions), OLX.kz (`kz.slando`, `www.olx.kz`; found only with an itunes lookup `country=kz`). Weaker block: DeepL `/ul/`, ElevenReader `/readerapp`, Kindroid (`/*` on `kindroid-ai.firebaseapp.com`, the auth domain; kindroid.ai has no AASA), Egern `egern://` (vendor docs). noScheme: QQ (`qm.qq.com` catch-all is also claimed by TIM, same reason as `vk.me`), Clock (`clock-*` schemes exist in MobileTimer.framework but are undocumented and switch tabs, so they could close the label editor; worth one device test), Fizzy (catch-all, but the root is the board), Locally AI (only a login-callback path), Burner, Bumble, KeySpeech, the OpenCode mobile build, a sideloaded PiliPlus (`bilibili://` is shared), the Reminders creation view service, and the Notes and Linear share extensions. GitHub code search rate-limits at 10 requests a minute: batch the `gh search code` calls.

Previous run 2026-10-10 (weekly GA batch, automated) - 24 unhandled bundle IDs in the 28-day window (115 IDs / 322 events overall; 20 `new`, 2 `apple-new`, 2 variants). Added 11 return-URL mappings and 13 `knownNoSchemeHosts` entries (after review, Superhuman and Hark Pro moved to `knownNoSchemeHosts`: an inbox root and a `/chat` link would pull the user out of the draft, so the PR ships 9 mappings and 15 noScheme entries); the script reports "nothing new" afterwards. Root or catch-all: Superhuman (`https://mail.superhuman.com/`, AASA component `*`) and bb (`bb://`, Expo `scheme` in get-bb/bb, a TestFlight build not on the App Store). Weaker block (AASA lists only a specific path): Taimi `/applink`, Toggl Track `track.toggl.com/timer/` (toggl.com itself has no AASA), Dialpad `/app/` (bundle id `co.switch.Switch`), Hark Pro `hark.com/chat`, Picsart `/open`, Tesla `/1/app/home` (tesla.com blocks direct AASA reads; Apple's CDN mirror `app-site-association.cdn-apple.com/a/v1/<domain>` works), Meine BARMER `/barmer/foreground`; vendor-doc schemes `onenote://` and `ivory://` (docs show only parameterised forms). noScheme: iSH (own Info.plist registers no URL types), Comet, TextNow (webcredentials-only AASAs), Adam4Adam, SSHHIP, Anker eufy (no AASA), Bharat Matrimony (deep paths only), Alexa (`com.amazon.echo`, web-app shell only) and Zoho Mail (fragment-gated inbox link would pull the user out of the draft), plus Mail compose and Save to Files system sheets, the Signal share extension and a dev build of the T3 Code fork. Identity checks: `co.switch.Switch` is Dialpad, `com.security.BatteryCam` is eufy, `com.tinginteractive.usms` is TextNow.

Previous run 2026-10-03 (weekly GA batch, automated) - 15 new bundle IDs in the 28-day window (33 events). Added 8 return-URL mappings and 7 `knownNoSchemeHosts` entries; the script reports "nothing new" afterwards. Scheme from the app's own source: Standard Notes registers `$(PRODUCT_BUNDLE_IDENTIFIER)` as its only URL scheme, so `com.standardnotes.standardnotes://`. AASA at the root or a catch-all: `com.microsoft.officemobile` (now Microsoft 365 Copilot, `https://m365.cloud.microsoft/`), Skout, Carousell (`www.carousell.sg`; `www.carousell.com` answers with a Cloudflare challenge), Apple Support (`https://getsupport.apple.com/`, catch-all `/*`). Weaker block: Muse from Meta (`com.facebook.hatch`, `https://muse.ai/open_hatch`, AASA has no root path), Taskrabbit (`/dashboard`), Photos (`photos-redirect://`, community lists only, not read from a simulator runtime). noScheme: Satisfyer Connect, Yandex Telemost (AASA covers meeting links only), Bitrix24 (per-portal deep paths only), Grindr (blog paths only), FlickNote, Presence, and `com.museai.asst.mobile` (not on the App Store).

Previous run 2026-09-28 (weekly GA batch, automated) - one new bundle ID in the 28-day window (`com.omachala.happy`, 2 events): a personal fork of Happy whose `app.config.js` registers the same `happy://` scheme as the already-mapped `com.ex3ndr.happy`, so it went into `knownNoSchemeHosts` (shared scheme, never map). No return-URL mappings added. The script reports "nothing new" at the default settings. Follow-up the same day, after Anton reported that Orca never returned: a `gh search code` sweep over every `knownNoSchemeHosts` entry moved four open-source apps to `knownURLs` with schemes read from their own repos (`com.stably.orca.mobile` `orca://`, `com.t3tools.t3code` `t3code://`, `h3p.Neon-Vision-Editor` `neonvisioneditor://`, `xyz.block.buzz.mobile` `buzz://`), and mapped the newly seen `com.google.Drive` to `https://drive.google.com/drive/my-drive` (AASA path `*/drive/*my-drive`). `com.t3tools.t3code.swiftui` stays noScheme: it is a third-party fork build with no verifiable mapping.

Previous run 2026-09-27 (second pass) - cleared the 35 single-event bundle IDs left over from the first pass, plus Bear, which arrived since. Added 24 return-URL mappings (9 schemes read from the app's own source or the simulator runtime, 5 AASA-confirmed universal links, 10 under the weaker block) and 12 `knownNoSchemeHosts` entries. The script now reports "nothing new" at the default settings. Also rewrote the Prerequisites: the documented `gog auth add --services analytics` command both narrows the token and is refused by Google because of stale YouTube grants on gog's OAuth client, so the remote flow with `include_granted_scopes` stripped is the working recipe. Findings worth keeping: `ru.yandex.mobile.search` is Yandex **Browser**, not the Yandex app (`ru.yandex.mobile`); X Chat and QuickPaste have no way back at all; Brave and Firefox also claim `http`/`https`, so map only `brave://` / `firefox://`; Apple's Translate and Image Playground are only localization stubs in the iOS 27 simulator runtime, so their schemes cannot be read there.

Previous run 2026-09-27 (first pass) - first run on the gog pipeline (`scripts/unrecognized_host_apps.py`, 28-day window, 132 bundle IDs / 528 events, 29 rows with two or more events). Added 17 return-URL mappings and 12 `knownNoSchemeHosts` entries; after the edit the script reports "nothing new" at `--min-events 2`. Twelve mappings are AASA-confirmed at the root or a catch-all path, five went in under a weaker block (AASA matches only a specific page, or the scheme comes from vendor docs). Identity checks via `itunes.apple.com/lookup?bundleId=` paid off: `co.anysphere.sand` is Grok Bot by X, not Cursor (its x.ai AASA matches only concrete share ids, so noScheme); `com.jiangjia.gif` is Kuaishou; `com.supersethealth.superset` is now Bevel; `ru.yandex.uber` now belongs to Fasten. VK's main client went in as `https://vk.com/feed`, not `vk://`, because several VK apps share the team. `com.apple.Preferences` went to noScheme: its only route is the private `App-prefs://`. The 34 single-event bundle IDs were left for a later batch. Previous run 2026-09-12 (19 mappings, 16 noScheme) established: the AASA is often the fastest primary source even for apps that do have a scheme; an app's build manifest beats its Info.plist when the scheme is a build variable; Telegram forks must never be mapped to `tg://`; share extensions go to noScheme, editor extensions whose content lives in the parent app are aliased to it.

You are given the following context:
$ARGUMENTS

## Task

Pull the `unrecognized_host_app` bundle IDs from Google Analytics, work out which ones need a return URL, and add the mappings to the app.

## Prerequisites (one-time)

The data comes from the GA4 Analytics Data API through the `gog` CLI (`brew install gog` if missing). The stored gog token for `anton.novoselov@gmail.com` must carry the `analytics.readonly` scope; the default services do not include it. Check with `gog auth list -p`: the services column must include `analytics`. The Mac token has had it since 2026-09-27, so this is only needed after a token reset.

**Do not run a bare `gog auth add ... --services analytics --force-consent`.** It fails in two ways:
- `--services` *replaces* the token's service set, so passing only `analytics` would leave a token with nothing else. Always pass the full current list from `gog auth list -p`, plus `analytics`.
- gog's OAuth client once received YouTube grants, and gog adds `include_granted_scopes=true` to every consent URL. Google merges those old grants into the request and refuses it: "Access blocked: Authorization Error ... scopes that cannot be requested together (youtube.force-ssl, drive.file, youtube, ...)", Error 400 `invalid_request`.

What works is the remote flow, with that flag stripped from the URL:

```bash
SERVICES=appscript,calendar,chat,classroom,contacts,docs,drive,forms,gmail,people,sheets,slides,tasks,analytics   # current list + analytics
# 1. print the consent URL, drop the scope-merge flag, open it
gog auth add anton.novoselov@gmail.com --services $SERVICES --force-consent --remote --step 1 \
  | awk -F'\t' '/^auth_url/{print $2}' | sed 's/&include_granted_scopes=true//' | xargs open
# 2. approve; the browser lands on an unreachable http://127.0.0.1:<port>/oauth2/callback?... page. That is expected.
#    Copy that full URL, then exchange it (within ~5 minutes of step 1):
gog auth add anton.novoselov@gmail.com --services $SERVICES --force-consent --remote --step 2 --auth-url '<callback URL>'
```

An agent can run both steps itself: step 1, hand the user the link, then run step 2 with the callback URL they paste back.

Verify:

```bash
gog ga report "$(cat internal/ga_property_id)" --dimensions eventName --metrics eventCount --from 7daysAgo --max 2 -p
```

A 403 `insufficientPermissions` means the scope is still missing; the script points back to this section. The GA4 property ID (the property behind the Firebase project `vivadicta`) is private: it lives in the gitignored `internal/ga_property_id`, which the script reads (`$GA_PROPERTY_ID` overrides it). The account ID, the Explore report URL and the OAuth client details are in `internal/firebase-analytics-events.md`. On a fresh clone, create `internal/ga_property_id` first. The event is `unrecognized_host_app`, the bundle ID lives in the custom event dimension `bundle_id` (registered 2026-02-24; older hits show as `(not set)`).

## Instructions

1. **Read the current mappings** from `VivaDicta/VivaDictaApp.swift` — find the `knownURLs` dictionary inside `returnURL(forHostId:)`. The `knownNoSchemeHosts` set lives just above it, in `attemptReturnToHost(hostId:)`.

2. **Pull and diff the analytics data** with the repo script, which runs `gog ga report`, filters the event client-side (the CLI has no filter flag) and compares every bundle ID against both tables in the local Swift file:

   ```bash
   scripts/unrecognized_host_apps.py                  # last 28 days, actionable rows only
   scripts/unrecognized_host_apps.py --days 90 --all  # longer window, include mapped/noScheme rows
   scripts/unrecognized_host_apps.py --json /tmp/unrecognized.json   # machine-readable copy
   ```

   The default window is 28 days, which is what the weekly run wants: old app versions keep reporting apps that are already mapped, and the script hides those. Exit code 3 means nothing actionable - stop and say so. Use `--min-events 2` to skip singletons when the list is long; singletons still deserve a look when they are obviously popular apps.

   **Fallback only if the API is unavailable:** the user can paste a screenshot or list from the GA Explore exploration "Unrecognized Host Apps" (URL in `internal/firebase-analytics-events.md`; also reachable from Firebase Console → Analytics → "View more in Google Analytics"). Then do the cross-reference from step 3 by hand.

3. **Review the script's categories** — it prints one of these per bundle ID; check the automatic verdicts rather than re-deriving them:

   **`mapped`** — already in `knownURLs` (hidden unless `--all`; it shows up from app versions that predate the mapping)

   **`noscheme`** — already in `knownNoSchemeHosts` (hidden unless `--all`)

   **`variant:<id>`** — same app as a mapped `<id>` under a different bundle ID: a team-ID prefix (`4GU63N96WE.com.p5sys.jumpdesktop`), a regional build (`com.amazon.AmazonDE`), or an app extension (`net.whatsapp.WhatsApp.ShareExtension`). Aliasing a prefixed or regional build to the same URL is safe. An *extension* is a judgement call — returning to the parent app is not the surface the user was in. The script only detects prefix/suffix variants; spot regional builds (`AmazonUK` vs `Amazon`) yourself.

   **`apple-new`** — `com.apple.*` not in either table. Usually a system service that cannot be returned to (`com.apple.SafariViewService`, `com.apple.springboard`, `com.apple.siri`) and belongs in `knownNoSchemeHosts`; some Apple apps do have schemes (`shortcuts://`, `mobilenotes://`, `maps://`), check the simulator runtime binary before deciding.

   **`new`** — real third-party app not yet in either table. These are the research queue.

   **`not-actionable`** — `(not set)`, pre-custom-dimension data. Ignore.

4. **Research a way back** for each `new` app. Search for:
   - "[app name] iOS URL scheme"
   - "[app name] deep link"
   - "[bundle id] URL scheme"
   - Known URL scheme databases and GitHub repos

   Two sources beat any blog list, and are worth the extra step for high-volume apps:
   - **The app's own registration** — its open-source `Info.plist` or build file (`CFBundleURLSchemes`), or, for Apple apps, the binary in a simulator runtime under `/Library/Developer/CoreSimulator/.../RuntimeRoot/Applications/`.
   - **The app's AASA file** — `https://<domain>/.well-known/apple-app-site-association`. If it lists the bundle ID, the matching `https://` URL is a valid fallback for an app that registers no custom scheme. This works *only* on this code path, because the lookup runs solely for the app the keyboard was just typing into, so it is installed by definition.

   Before filing an app as noScheme, run `gh search code '"<bundle id>"'` across GitHub. "No AASA" says nothing about a custom scheme: Orca, T3 Code, Neon Vision Editor and Buzz all sat in `knownNoSchemeHosts` while their own repos registered `orca`, `t3code`, `neonvisioneditor` and `buzz`. Expo apps declare it as `"scheme"` in `app.json` / `app.config.{js,ts}`; Flutter apps keep the bundle ID in `ios/Flutter/*.xcconfig` and the scheme in `ios/Runner/Info.plist`. Ignore hits in `getdictus/dictus-ios` `KnownAppSchemes.swift`: it is a port of this table, not independent evidence.

   Watch for schemes shared between apps. Swiftgram registers `tg://` *and* `telegram://` alongside official Telegram; iOS picks between claimants unpredictably, so map only a scheme the app owns outright (`sg://`).

5. **Output a summary table** with:
   - Bundle ID
   - Event count
   - Category (mapped / variant / apple-new / new / not actionable)
   - Return URL (if found), confidence level and the source it came from

6. **After user confirms** which entries to add, update `VivaDicta/VivaDictaApp.swift`:
   - Apps with a way back → the `knownURLs` dictionary in `returnURL(forHostId:)`
   - Apps with none → the `knownNoSchemeHosts` set, so they stop being reported as unrecognized

   Re-run `scripts/unrecognized_host_apps.py` afterwards: every row you handled must now come back as `mapped` or `noscheme` (visible with `--all`), which also proves the Swift edit parses.

   **There is no plist step, and adding one is a regression.** `LSApplicationQueriesSchemes` was deleted on 2026-08-29 along with the `canOpenURL` gate it existed to permit. Apple caps that array at 50 entries, and past the cap `canOpenURL` returns false whether or not the app is installed — which silently killed the newest mappings. `UIApplication.open` needs no declaration and reports failure through its own result, so the table can now grow without limit. Do not reintroduce either.

7. **Update the "Last run" line** at the top of this file with the date and what changed.

<IMPORTANT>
- Do NOT add URL schemes you are not confident about without user confirmation
- Low-confidence schemes should be flagged — the most reliable verification is the app's own `CFBundleURLSchemes`, from its source, its shipped binary, or an installed copy
- Some bundle IDs (Apple system services, embedded browser views) are not actionable and should be called out as such
- Treat the event counts as a floor, not a census. `.unrecognizedHostApp` only fires when the keyboard resolves a host bundle ID, so any period where resolution was broken under-reports every app at once
- The script reads the tables from the working tree, so run it on the branch you are about to edit; a parse failure ("could not parse knownURLs / knownNoSchemeHosts") means the Swift declarations moved or were renamed - fix the regexes in `scripts/unrecognized_host_apps.py`, do not fall back to screenshots
</IMPORTANT>
