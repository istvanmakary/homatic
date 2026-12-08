# Otthon – natív iOS kliens (prototípus)

SwiftUI app, ami a HA Lovelace dashboard-configot WebSocketen lekéri, és natívan rajzolja ki (élő állapotok, `subscribe_entities`).
Külső függőség nincs. iOS 18+, Xcode 27.

## Futtatás
- **Saját telefon:** nyisd meg a `HANative.xcodeproj`-ot, Signing & Capabilities → Team: a saját Apple ID-d (ingyenes is jó,
  akkor 7 naponta újra kell telepíteni), majd válaszd ki az iPhone-t és Run.
- Első indításkor helyi cím, opcionálisan Nabu Casa cím, majd **Bejelentkezés** a HA saját login oldalán (jelszó + MFA, OAuth;
  a távoli címen, ha van, különben a helyin). A refresh token a Keychainben marad, a 30 perces access token csak memóriában
  (`Core/HAAuth.swift`; előtérben lejárat előtt 5 perccel frissül, visszavont tokennél újra-login képernyő). A `client_id`
  `https://auth.homatic.app/` – Cloudflare Worker, forrás: `../auth-page/` (`npx wrangler deploy`).
  A „Token megadása” alatt továbbra is megadható **hosszú élettartamú token** (HA → Profil → Biztonság); régi telepítéseknél ez marad.
  Debug: `HA_AUTH_EXPIRED=1` – az access token mindig lejártnak számít (minden csatlakozás refresh-el), a log mutatja az időket.
- **Szimulátor (debug):** `HA_URL`, `HA_TOKEN`, `HA_DASHBOARD` környezeti változókkal is indítható
  (`SIMCTL_CHILD_*` a `simctl launch`-hoz) – ezeket nem menti el.

## Felépítés
- **Helyi / távoli:** Profil → Szerver → Címek. Wi-Fin/Etherneten előbb token nélkül megnézi, hogy a helyi cím
  HA-ként válaszol-e (`GET /api/` → 401, max 2,5 mp); ha igen, oda csatlakozik, különben Nabu Casára. Mobilneten egyből távoli.
  Hálózatváltáskor (NWPathMonitor) és előtérbe jövéskor újradönt. Ha a helyi cím elutasítja a tokent (idegen HA), távolira vált.
  SSID-alapú döntés nincs: az „Access WiFi Information” képességet az ingyenes (personal) Apple team nem támogatja.
- **Csúszkák:** tap a csúszkán → +/- gombok; húzás a csúszkán; hosszan nyomva bárhol a kártyán és jobbra-balra húzva állítja
  (mozdulat nélkül elengedve: hold_action). Lámpánál tap a csúszkán kívül = toggle.
- **Siri / Shortcuts** (`Intents/`, App Intents – extension és Siri entitlement nem kell): kapcsolás, be/ki, nyitás/feloldás,
  jelenet/szkript, állapot-lekérdezés. A frázisok angolok (`AppShortcuts.xcstrings`; a Siri nem beszél magyarul), pl.
  „Turn on *nappali lámpa* in Homatic”. Az entitáslista minden csatlakozás után az app containerbe mentődik
  (`siri-catalog.json`, rejtett és diagnosztikai entitások nélkül), így Siri UI és szerver nélkül is látja. Hogy Siri mit
  használhat, azt a **Profil → Siri, widgetek és Parancsok** dönti el (alapból semmit): kategóriánként „Mind” (a később jövő entitások is),
  és egyenként be/ki (`Intents/SiriExposure.swift`, UserDefaults `siri_exposure`; a HA-ban nem változik semmi). Kikapcsolt entitást
  mentett parancs sem futtat; a névegyezés kis/nagybetű-
  és ékezetfüggetlen. Futáskor ha az app előtérben és csatlakozva van, annak socketjét használja, különben egy REST kérés
  (`Core/HAQuickClient.swift`) ugyanazzal a helyi/távoli útvonalválasztással. Zár feloldása / redőny-kapu nyitása csak feloldott
  telefonon, vagy az „Open …” akcióval Face ID után.
- `Core/` – `HAConnection` (WebSocket, auth, parancsok, feliratkozások, újracsatlakozás), `HAStore` (entitások – mindegyik külön
  `@Observable`, így csak az érintett kártya rajzolódik újra), formázás, MDI → SF Symbol ikonok.
- `Lovelace/` – akciók (tap/hold/icon_tap, megerősítés, navigate `#hash` → Bubble pop-up), láthatóság (screen / state /
  numeric_state / and / or), élő Jinja sablonok (`render_template`).
- `Cards/` – natív kártyák. Kész: tile, heading, markdown (bekezdés, címsor, lista, idézet, táblázat, `<small>`/`<b>`/`<br>`), entities, button, glance, gauge, history-graph, statistics-graph,
  conditional, stackek, grid, picture-entity (kamera), weather-forecast, Bubble Card pop-up (sheet), auto-entities (template filter),
  mushroom (tile-ként, template, title, chips), mini-media-player, apexcharts (history-graph-ként),
  light / thermostat / humidifier (gyűrűs tárcsa), alarm-panel (kódbillentyűzet, ha `code_format: number`), sensor (grafikonnal),
  entity-filter, todo-list (`todo/item/list`), calendar (`calendar.get_events`), logbook, clock, iframe (nem perzisztens WKWebView,
  csak http/https), map (MapKit), picture, picture-elements, plant-status, statistic, area (terület-, entitás- és eszközregiszter),
  az összes energy-* kártya (`energy/get_prefs` + óránkénti / napi `change`; a date-selection a dashboard közös időszakát állítja,
  `DashboardContext.energy`), custom:button-card (JS-sablonok nélkül), custom:mini-graph-card, custom:layout-card.
  Ismeretlen kártya → helyettesítő.
- Navigáció: alsó sáv max. 5 elemmel – a dashboard-sorrend első 4 (HA oldalsávban látható) eleme
  + **Profil** (a többi dashboard, kapcsolat, kijelentkezés). Az utoljára nézett dashboard nyílik meg.
  A sorrend alapból a HA oldalsávé (frontend user data `sidebar`); **Profil → Dashboardok sorrendje** alatt átrendezhető –
  ez csak az appban tárolódik (UserDefaults `dashboard_order`), a HA-ban nem változik semmi. Új dashboardok a lista végére kerülnek.
- **Zene** (ha fut a Music Assistant integráció és vannak MA lejátszók): natív dashboard, a MA panel helyén a sorrendben
  (`navigate` a MA panelre is ezt nyitja). `Core/MusicAssistant.swift`, `Core/MAClient.swift` + `Views/Music/`.
  - **MA API a HA ingressen át** (`MAClient`): `supervisor/ingress/info` → add-on ingress URL, `supervisor/ingress/session` → friss
    session, majd `<ingress>/ws` a session cookie-val – ugyanaz a HA token, új titok nincs; nem admin felhasználóval is megy, ha a
    MA panel nem csak adminoknak szól (a `supervisor/api` admint kérne). Innen jön a minőség
    (`provider_mappings[].audio_format` → „FLAC 24/96”, „OGG 320”), az ajánlások (Tidal mixek stb., `music/browse
    <provider>://recommendations`) és a lejátszók MA-beli elrejtése (`hide_player_in_ui`, entitás ↔ `player_id` a registry `unique_id`-ből).
    Ha nem elérhető, a HA szolgáltatások mennek (minőség és ajánlások nélkül). Spotify mixek nincsenek: a Spotify API ezeket nem adja ki
    (a generált listák – Discover Weekly / Heti kaland, Daily Mix – a Web API-n 2024 nov. óta nem érhetők el; Spotify Connecttel indítva a Zene fül mutatja és vezérli).
  - Könyvtár-főoldal: legutóbb játszott albumok / listák, kedvenc listák / albumok / rádiók / előadók, a streaming ajánlások, a MA saját
    polcai (`music/recommendations/items`, provider `recommendations`: legutóbbi / legtöbbet játszott / elfelejtett / véletlen…, a főoldalon már meglévők nélkül),
    kategóriák lapozó listával (rendezés, csak kedvencek, szűrés) – `music_assistant.get_library`.
  - **Zene beállítások** (fogaskerék jobb fent, `Views/Music/MusicSettings.swift`):
    - Hangerő: minden hangszóró (MA csoport-lejátszók nélkül) egy csúszkával.
    - Források: a MA `providers` zene-példányai a MA-beli nevükkel („Lilla Spotify”), kapcsolóval. Telefononként tárolva
      (UserDefaults `music_hidden_sources`, a kikapcsoltak). A főoldal és a könyvtár csak a bekapcsoltakat mutatja (a MA szűr:
      `library_items` `provider` lista, `recommendations/items` `providers`; a streaming ajánlások szolgáltatónként); a keresés mindig mindenben keres. Ha egy könyvtár-elem
      kikapcsolt és bekapcsolt forrásban is megvan, a bekapcsoltból szól (`<példány>://<típus>/<id>`). A forráscímkék a példány nevét írják.
    - Csoportosítás drag & droppal: hangszórót egy másik kártyájára húzva `media_player.join`, a „leválasztás” sávra húzva `unjoin`.
      Nincs márkához kötve: csak a HA grouping feature-t jelző hangszórók vesznek részt, és egy kártya csak olyat fogad, amit a MA
      `can_group_with` listája szerint a vezetője mellé lehet tenni (megnyitáskor és (un)join után a `players/all` újra lekérve).
  - Csoportok: a vezető a `group_members` első eleme; a tagok nem külön sorok a választóban, a név „Nappali + Konyha”, 3+ tagnál
    „Nappali + 2”. A Most szól lapon csoportnál egy közös hangerő (arányosan állít mindet), lenyitva hangszórónként külön.
  - Keresés (`music_assistant.search`, 350 ms debounce): típus-chipek, „Csak könyvtár”, típusonként szakaszolt eredmények, legutóbbi keresések.
  - Lefúrás `media_player/browse_media`-val (MA uri): előadó → albumok + számok, album / lista → számlista
    (tap a számra = a lista lejátszása attól a számtól, `start_item`).
  - Elem-menü: Lejátszás most / Következőként / Sor végére / Keverés / Rádió mód (`music_assistant.play_media`) a kiválasztott lejátszón.
  - Fent a kiválasztott hangszóró (tap → választó). Mini-lejátszó alul; **Most szól** lap (a ténylegesen streamelt minőséggel): folyamatjelző + tekerés, shuffle / repeat, hangerő / némítás, kedvenc
    (`*_favourite_current_song` gomb), „Lejátszás itt” lejátszóválasztó, Következik (`music_assistant.get_queue`).
  - Debug: `HA_MUSIC_QUERY`, `HA_MUSIC_ITEM` (`type|uri|név`), `HA_MUSIC_NOWPLAYING` indítási változók (csak DEBUG build).
- `Views/` – dashboard (sections 12 oszlopos rács, max_columns, masonry), badge-ek, header, more-info sheet
  (fény fényerő, klíma cél/mód/preset, select, number, zár, redőny, média; szenzoroknál 24 órás diagram,
  termosztátnál mért + cél hőmérséklet és fűtési szakaszok 24 órára (`history` attribútumokkal), a numerikus szenzorok kivételével 48 órás napló – `logbook/get_events`, ki/mi csinálta: személy a `person.*` `user_id`-ja
  alapján, automatizálás / script / ütemező neve, különben „Kézi / eszköz”).
  - Debug: `HA_MORE_INFO=<entity_id>` indításkor teljes magasságban megnyitja az entitás sheetjét (csak DEBUG build).
- **Statisztika** (`Views/StatisticsScreen.swift`): a részletekből („Statisztika ›”) és a history-graph / statistics-graph /
  apexcharts kártyára koppintva (ha a kártyának nincs saját `tap_action`-je). 24 óra / 7 nap / 30 nap / 1 év, periódus léptetés,
  több entitásnál ki-be kapcsolható chipek, húzással érték-buborék (a grafikonon belül marad; idősávnál az állapot +
  időtartam a sáv alatt, napi oszlopoknál a nap értéke). Csíptetéssel nagyítás (max ~1 óra / 6 óra / 1 nap / 1 hét látszik),
  utána oldalra görgethető – a képernyő idő-grafikonjai együtt mozognak; „Nagyítás N× – teljes nézet” gomb állítja vissza.
  - Mérés: 24 órán nyers history, felette hosszú távú statisztika (óra / nap / hét) átlag vonallal és min–max sávval.
  - Számláló (`state_class: total(_increasing)`): `change` oszlopok óránként / naponta / havonta.
  - Termosztát: mért + cél + fűtés (csak 24 óra / 7 nap – részletes history kell), 7 napnál napi fűtési órák.
  - Ki/be entitás: idősáv, 7 / 30 napnál napi bekapcsolt idő; összesítő csempék (min / max / átlag / összesen / bekapcsolások).
  - Debug: `HA_STATS=<id1,id2>|<day|week|month|year>` indításkor ezt nyitja meg (csak DEBUG build).

## Katalógus + screenshot diff (csak DEBUG)
Szerver nélkül, determinisztikus adatokkal végignézhető minden kártya × állapot, plusz a valós dashboardok pillanatképe.
- **Mock backend** (`Core/MockBackend.swift`): ha a `HAConnection.mock` be van állítva, nincs socket – a parancsokra /
  feliratkozásokra helyben válaszol (`subscribe_entities`, `lovelace/config`, history / statistics / logbook generálva vagy
  rögzítve, `render_template` térképből vagy egyszerű `states()` / `state_attr()` / `is_state()` behelyettesítéssel, különben a
  nyers sablon). A `call_service` naplózódik és egyszerű állapotváltást küld vissza (toggle, fényerő, zár, redőny, hangerő…),
  így a kártyák vezérlői a katalógusban is „működnek”.
- **Zene esetek** (`Gallery/MusicStories.swift`): főoldal (egy hangszóró / csoport, csak Lilla Spotify), keresés fióknevekkel,
  beállítások (külön / 2 / 4 hangszórós csoport), Most szól (1 / 2 / 4 hangszóró, lenyitott hangerők) – mock hangszórókkal és
  MA API-val (`MockBackend.musicAssistant`; a `join` / `unjoin` a mockban is átrendezi a csoportokat).
- **Esetek** (`Gallery/Stories.swift`): kártyatípusonként, állapot-variánsokkal (be / ki / unavailable / unknown, hosszú név,
  hiányzó entitás, láthatóság 390 vs 1024 szélességen…). Új eset: egy `Story(...)` sor a megfelelő listába.
- **Indítás** (szimulátor, `SIMCTL_CHILD_*`, vagy Xcode scheme env):
  - `HA_GALLERY=1` – katalógus: csoportok → eset sötét + világos módban, állapotváltó, szolgáltatáshívás-napló, config.
  - `HA_STORY=<id>` – egy eset teljes képernyőn (`HA_SCHEME=light`, `HA_STORY_PAGE=n`); `HA_STORY=list` kiírja az id-ket.
  - `HA_FIXTURE=<név>` – a **teljes app** (fülek, more-info, statisztika) offline, a pillanatképpel.
  - `HA_NOW=<ISO idő>` – rögzített „most” (grafikonok, relatív idők); a screenshot script ezt használja.
- Xcode canvas: `Gallery/Previews.swift` – csoportonként egy `#Preview`.
- **Valós pillanatkép:** `node scripts/fixture.mjs --name otthon-uj otthon-uj futes-dashboard` → `ios-app/fixtures/<név>.json`
  (csak olvas a HA-ból: config, hivatkozott állapotok, kiértékelt sablonok, rövid history; token / koordináták nélkül,
  user_id anonimizálva). A fájl **nincs a bundle-ben**: a DEBUG kód a forrásfából olvassa (szimulátor, preview) – release-be
  nem kerülhet. Otthoni állapotot tartalmaz, ne oszd meg. A „Dashboard: …” esetek ebből jönnek.
- **Demo dashboard:** `ios-app/fixtures/demo.json` – kézzel írt, kitalált adatok, minden támogatott kártya egy Sections
  és egy Masonry nézetben. Nem a `fixture.mjs` írja: új kártyánál kézzel kell bővíteni, hogy a „Dashboard: Demo”
  esetekben is benne legyen.
- **Screenshot diff:** `node scripts/stories.mjs [--device iphone|ipad] [--only <szöveg>] [--no-build]` – Debug build,
  minden eset sötétben és világosban (dashboardok csak sötétben, oldalanként), rögzített idővel és status barral, majd
  összevetés: `ios-app/snapshots/<device>/{baseline,current,diff}` → OK / CHANGED / NEW összesítő, a diff képen pirossal
  a változott pixelek, sárga kerettel a terület. Elfogadás: `node scripts/stories.mjs --accept [id…]`.
  Képösszevetés: `scripts/imgdiff.swift` (CoreGraphics, csatornánkénti tűréssel).
- **Minden App Store feltöltés előtt kötelező:** `node scripts/stories.mjs` (iPhone és `--device ipad`) → 0 CHANGED / FAILED.
  Minden CHANGED képet nézz át a `diff/` mappában; csak a szándékos változásokat fogadd el (`--accept <id…>`), a többit
  javítsd. A fixture-t ne frissítsd közben (új adat = minden dashboard kép CHANGED, elfedi a valódi hibát): friss
  pillanatkép (`scripts/fixture.mjs`) külön lépés, utána a `dashboard-*` képek újra-elfogadásával.

## Widgetek (`HomaticWidgets` extension)
- **Control Center / zárolt képernyő / Action gomb:** „Home Assistant eszköz” (be/ki), „Zár vagy redőny/kapu” (nyitás/
  feloldás zárolt telefonon Face ID-t kér, `authenticationPolicy`), „Home Assistant jelenet” (gomb).
- **Kezdőképernyő:** Kapcsolók (kicsi 1, közepes 4, nagy 8 entitás; koppintás = kapcsolás, zár/redőny csak feloldott
  telefonon), Állapot (kicsi/közepes + zárolt képernyő: kör, téglalap, sor; koppintás → `homatic://entity/<id>` →
  more-info az appban).
- **Állapotok:** több entitás egy widgetben (kicsi 2, közepes 4, nagy 8, zárolt képernyő téglalap 3 sor); közepes / nagy
  méretben soronként külön link az entitásra.
- **Live Activity:** more-info → „Követés Live Activityben”. Push nincs: csak amíg az app fut, addig frissül.
- Az entitás a widget szerkesztésében választható, ugyanabból a listából, amit a Sirinek engedélyeztél (Profil → Siri, widgetek
  és Parancsok; `SiriExposure`, App Group). Ha utólag kikapcsolod, a widget „Nincs bekapcsolva” lesz, és nem kapcsol.
- Közös kód: `Shared/` (mindkét target tagja). App Group `group.com.istvanmakary.homatic`: címek (UserDefaults suite),
  `siri-catalog.json`, `widget-states.json` (a widgeteken lévő entitások utolsó állapota). Token: megosztott Keychain-csoport
  `<team>.com.istvanmakary.homatic.shared`; a régi tételt és a régi UserDefaults-címeket az app első indításkor átmozgatja.
- A widget csak REST-et használ (`HAQuickClient`, local → remote), 20 percenként frissül, hibánál a cache-ből rajzol
  (offline jel). Amíg az app fut, a socket változásait legfeljebb percenként a cache-be írja és újrarajzoltatja a widgeteket
  (`Core/WidgetSync.swift`).
- Verzió: a `CURRENT_PROJECT_VERSION` / `MARKETING_VERSION` az extension targetben is szerepel, a kettőnek egyeznie kell.

## Hiányzik / ötletek
card_mod CSS (szándékosan nincs), scheduler-card szerkesztő, tile `features`, kamera élőkép (most 10 mp-es állókép),
offline cache az utolsó állapotról (az appban; a widgeteknek már van), Live Activity push-frissítés (APNs), push.
