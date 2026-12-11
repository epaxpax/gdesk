# GDesk

[![CI](https://github.com/epaxpax/gdesk/actions/workflows/ci.yml/badge.svg)](https://github.com/epaxpax/gdesk/actions/workflows/ci.yml)
[![CodeQL](https://github.com/epaxpax/gdesk/actions/workflows/codeql.yml/badge.svg)](https://github.com/epaxpax/gdesk/actions/workflows/codeql.yml)
[![Latest release](https://img.shields.io/github/v/release/epaxpax/gdesk)](https://github.com/epaxpax/gdesk/releases/latest)
![Platform: macOS 26+, Apple Silicon](https://img.shields.io/badge/platform-macOS%2026%2B%20%C2%B7%20Apple%20Silicon-black?logo=apple)
![Swift, AppKit](https://img.shields.io/badge/Swift-AppKit-F05138?logo=swift&logoColor=white)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

**[Weboldal](https://epaxpax.github.io/gdesk/)** · *Nyelvek: [English](README.md) | Magyar*

A GDesk egy könnyű, natív macOS-app a Google Workspace-hez. A Naptár, a Gmail, a Chat, a Meet és a
Drive egy ablakban, oldalsávval érhető el, a menüsoron pedig ott a következő meeting, a visszaszámlálás
és az olvasatlan chatek száma. Az üzenetek valódi macOS-értesítésként jönnek, a meetingekhez egy
kattintással csatlakozol, a hívás pedig egy kis lebegő panelben folytatódhat, amíg mással dolgozol.

Swiftben készült, AppKittel és WKWebView-val. Nincs benne Electron vagy Chromium, nem kell hozzá Google
API-kulcs, és OAuth-app sincs mögötte.

![A GDesk főablaka oldalsávval, megnyitott Google Chattel](docs/images/hero.svg)

<sub>A leírás képei illusztrációk, kitalált adatokkal.</sub>

## Funkciók

### Egy ablak a Workspace-hez

- **Öt app, egy bejelentkezés.** A Naptár, a Levelek, a Chat, a Meet és a Drive közös munkamenetet
  használ, elég egyszer bejelentkezni. Váltani ⌘1–⌘5-tel vagy az oldalsávval lehet; ha az éppen aktív
  fülre kattintasz, visszaugrik a kezdőoldalára.
- **Olvasatlan-jelvények** az oldalsávon és a Dock-ikonon (levél és chat együtt).
- **Gyorskereső.** ⌘K-val, bármelyik appból pedig ⌥⌘K-val kereshetsz a Chat-beszélgetéseid között.
  Az olvasatlanok vannak elöl, ↩ megnyitja a beszélgetést, ⌘↩ külön ablakban nyitja meg.
- **Beszélgetés külön ablakban.** Bármelyik Chat-beszélgetés kivehető egy kis lebegő ablakba (⇧⌘O).
- **Nagyítás** 67 és 200% között, igény szerint csak a szövegre, az eszköztáron vissza, előre és
  újratöltés gombbal.
- **Doc, Sheet vagy Slides bezárása** az eszköztár ✕ gombjával. A Vissza egy lépésben kilép a
  szerkesztett dokumentumból is, mentetlen változásnál pedig előbb rákérdez.
- **Apró Chat-finomítások.** Az elolvasott terek halványabbak az oldalsávon, a profilképek kicsit
  nagyobbak, a nyitott beszélgetés pedig a legfrissebb üzenetnél marad.
- **A Chat alvás után újracsatlakozik.** Ha a Mac felébred, a Chat és a kiugrott beszélgetések
  újratöltődnek, amint van hálózat, így nem ragad be a „Csatlakozni próbálunk” sáv. Hívás közben
  és félbehagyott gépelésnél kimarad.
- **Takarékos.** Induláskor csak a Chat töltődik be, a többi fül az első megnyitáskor. A háttérben
  álló füleket egy idő után elaltatja (a Meetet hamarabb, a Chatet soha), memóriaszűkében pedig még
  hamarabb. Azt a fület, ahol elküldetlen piszkozat vagy futó feltöltés van, nem bántja.
- **Natív megjelenés.** macOS 26-on Liquid Glass oldalsáv, Meet-hívás közben pedig sötét ablak.
- **Angol és magyar felület**, a rendszer nyelvét követi. Csak a GDesk nyelvét a
  Rendszerbeállítások → Általános → Nyelv és régió → Alkalmazások alatt állíthatod át.
- **Indulás bejelentkezéskor.** Az első indításkor a GDesk felveszi magát a bejelentkezési elemek
  közé, hogy az értesítések mindig működjenek. A GDesk menüben (Indítás bejelentkezéskor) ki lehet
  kapcsolni.

### Menüsor

![A GDesk menüsori menüje a mai és holnapi meetingekkel](docs/images/menubar.svg)

<sub>A menüsori menü: Chat-állapot, mai és holnapi meetingek, olvasatlanok és gyorsműveletek.</sub>

- **Chat-ikon** az olvasatlan chatek számával és egy színes ponttal, ami a Chat-állapotodat mutatja (zöld, sárga
  vagy piros). Akkor is működik, ha a Google angolul, és akkor is, ha magyarul mutatja a Chatet.
- **Visszaszámlálás.** A meeting előtti utolsó fél órában az ikon mellett megjelenik a címe és a
  hátralévő idő, 5 percnél narancssárgára, 1 percnél pirosra vált. Meeting közben a még hátralévő
  időt látod, hívás közben pedig egy piros „Hívásban” jelzést.
- **Meetinglista.** A mai meetingek és a holnapiak közül legfeljebb hat, a Meet-linkes eseményeknél
  egykattintásos **Csatlakozás** gombbal. Az egész napos, lemondott és elutasított eseményeket kihagyja.
- **Olvasatlanok.** A levelek és a chatek száma, alatta név szerint az olvasatlan Chat-beszélgetések.
- **Chat-állapot.** Automatikus, Távol vagy Ne zavarjanak (30 perctől 8 óráig), a Chat megnyitása nélkül.
- **Gyorsműveletek.** Új levél, új esemény, azonnali meeting, keresés a Drive-ban.
- **Meeting-címek elrejtése** a menüsoron, ami képernyőmegosztásnál jól jön.

### Értesítések

![Natív macOS-értesítés egy Chat-üzenetről, válaszmezővel](docs/images/notification.svg)

<sub>Chat-üzenet natív értesítésként, helyben válaszolható.</sub>

- **A Chat-üzenetek** natív értesítésként jönnek, a küldő nevével, az üzenet elejével és a
  profilképével. A **Válasz** gombbal közvetlenül az értesítésből válaszolhatsz; ha ez valamiért nem
  megy, a GDesk megnyitja a beszélgetést.
- **A meeting-chat üzenetei** hívás közben is szólnak, a Meet chat gombján pedig megjelenik egy piros
  pötty, hogy ne sikkadjanak el.
- **Új levélnél** a küldő és a tárgy látszik, hang nélkül.
- **Meeting-emlékeztető** 1 perccel a kezdés előtt, **Csatlakozás** gombbal. Mellé jön egy teljes
  képernyős emlékeztető is (alapból bekapcsolva), ezt nehéz nem észrevenni; ha már hívásban vagy,
  nem jelenik meg.
- **Bejövő Chat-hívásnál** egy kis panel ugrik fel **Felvesz** és **Elutasít** gombbal, és a Mac csörög, amíg nem reagálsz. A felvett hívás
  átkerül a Meet fülre.
- **Letöltések.** A fájlok a Letöltések mappába kerülnek, a Chatből letöltöttek rögtön a Gyorsnézetben
  nyílnak meg.

### Meetingek és hívások

![A lebegő mini hívópanel mikrofon-, kamera- és bontás gombbal](docs/images/mini-call.svg)

<sub>A mini hívópanel felül marad, amíg más appban dolgozol.</sub>

- **A Meet a GDeskben fut**: kamera, mikrofon, háttéreffektek és képernyőmegosztás is. A megosztás a
  kijelző natív felbontásával, legfeljebb 30 fps-sel megy, éles szövegre hangolva.
- **Mini hívópanel.** Ha hívás közben fület váltasz, bezárod vagy lekicsinyíted az ablakot, a Meet egy
  kis, mindig felül lévő panelbe költözik, mikrofon-, kamera-, bontás- és nagyítás gombbal. Ha
  nagyobbra húzod, vagy megnyomod a ⌥⌘D-t, rendes külön ablak lesz belőle.
- **Résztvevő-kártya.** Ha hívás közben valakire ráviszed az egeret, látod a fotóját, a nevét és az
  e-mail-címét (a meghívóból), **Levél**, **Időpont**, **Chat** és **E-mail másolása** gombokkal. A **Levél** a
  szokásos Gmail-ablakban nyit új üzenetet, kitöltött címzettel.
- **Csatlakozás némítva.** Alapból a GDesk a Meet csatlakozás előtti képernyőjén kikapcsolja a
  mikrofont és a kamerát. Mindkettő kikapcsolható a menüsori menüben.
- **Globális gyorsbillentyűk** bármelyik appból: ⌥⌘M mikrofon, ⌥⌘V kamera, ⌥⌘J csatlakozás a
  következő meetinghez.
- **Rendszer-mikrofon szinkron.** Ha a Mac bemeneti eszközét némítod (például a headset gombjával vagy
  egy némító segédappal), a Meet követi, és visszakapcsolásnál ugyanígy.
- **Értesítések visszatartása hívás közben.** Hívás alatt a levél-értesítések várnak, a hívás végén
  egy összesítőt kapsz. A Chat-üzenetek ilyenkor is átjönnek. A menüsori menüben (Értesítések némítása
  hívás közben) kikapcsolható.
- **Automatikus Ne zavarjanak.** Ha hívás indul és a Chat-állapotod Automatikus, a GDesk Ne
  zavarjanakra állítja, a hívás után pedig visszaállítja.
- **Hívás közben nem alszik el a kijelző.**

### Linkek és fájlok

- **Szigorú linkkezelés.** A Meet-, Naptár-, Levél-, Chat-, Drive- és Docs-linkek a megfelelő fülön
  nyílnak. A Google bejelentkezési és fiókoldalai az appban maradnak. Minden más az alapértelmezett
  böngésződbe megy, és csak `http`, `https` és `mailto` linket ad tovább. A Google
  `google.com/url?q=` átirányításait előbb kicsomagolja.
- **Fájl behúzása** a Finderből a Chatbe vagy a Meetbe (fájlonként legfeljebb 50 MB); a fájl az éppen
  írt üzenethez csatolódik.
- **A letöltések karanténba kerülnek**, ahogy a Safariban is, így a Gatekeeper megnézi őket megnyitás
  előtt.
- **Google-linkek megnyitása a GDeskben (opcionális).** A GDesk lehet az alapértelmezett böngésző:
  ilyenkor a Workspace-linkek a GDeskben nyílnak, minden más link pedig az előző böngésződbe megy
  tovább. Ugyanott vissza is lehet állítani. A `gdesk://meet.google.com/abc-defg-hij` formájú linkek
  is működnek.
- **Állapot-URL-ek.** A `gdesk://status/dnd/60`, `gdesk://status/away` és `gdesk://status/active`
  beállítja a Chat-állapotot, például a Parancsok appból.
- **Frissítéskeresés.** Indulás után kb. 20 másodperccel a GDesk megnézi a GitHubon a legfrissebb
  kiadást, és ha van újabb, felajánlja a letöltést. A GDesk menüből kézzel is lehet keresni.

## Követelmények

- Apple Silicon processzoros Mac
- macOS 26 (Tahoe) vagy újabb
- Google-fiók (személyes vagy Workspace)

## Telepítés

Homebrew-val:

```sh
brew trust epaxpax/tap
brew install --cask epaxpax/tap/gdesk
```

Ennyi: a cask leveszi a letöltés karantén-jelölését, így a GDesk rögtön indul.

Vagy töltsd le a legfrissebb `GDesk-x.y.z.dmg` fájlt a
[Releases](https://github.com/epaxpax/gdesk/releases) oldalról, és húzd a `GDesk.app`-ot az
`/Applications` mappába.

## Első indítás és engedélyek

![A GDesk által kért macOS-engedélyek ablakai](docs/images/permissions.svg)

<sub>Az engedélykérések az első indításkor.</sub>

| Engedély | Mikor kéri | Mire kell | Ha nem engedélyezed |
|---|---|---|---|
| Értesítések | Első indításkor | Üzenet-, meeting- és letöltés-értesítések | Nem jönnek bannerek, a jelvények és a menüsor ettől még működnek. |
| Naptárak | Első indításkor | Meetingek a menüsoron, emlékeztetők, csatlakozás a következőhöz | A menüben megjelenik a **Naptár-hozzáférés engedélyezése…** pont, ami a megfelelő beállításhoz visz. |
| Kamera, mikrofon | Az első Meet-hívásnál | Meet- és Chat-hívások | A többiek nem látnak és nem hallanak. A Rendszerbeállítások → Adatvédelem és biztonság alatt bekapcsolható. |
| Képernyő- és rendszerhang-felvétel | Az első képernyőmegosztásnál | Prezentálás a Meetben | A megosztás nem működik. |

A képernyőfelvétel kakukktojás: itt nincs egyszerű Engedélyezés gomb. Kapcsold be a GDesket a
**Rendszerbeállítások → Adatvédelem és biztonság → Képernyő- és rendszerhang-felvétel** alatt, aztán
lépj ki a GDeskből, és indítsd újra.

Ezután jelentkezz be a Google-fiókodba bármelyik fülön, a többi ugyanazt a munkamenetet használja.

## Naptár beállítása

A menüsori meetingek, az emlékeztetők és a ⌥⌘J nem a Naptár fülből dolgoznak, hanem a macOS
naptár-adatbázisából, az EventKiten keresztül. Ez szándékos: a GDesknek nincs Google API-kulcsa és
OAuth-appja, így nincs mit letiltania egy Workspace-adminnak (sok cégnél tiltják a nem ellenőrzött
OAuth-appokat), nem kell Google Cloud-projekt, és a meetinglista offline is megvan.

Ehhez a macOS-nek ismernie kell a Google-naptáradat:

1. Nyisd meg a **Rendszerbeállítások → Internetes fiókok** panelt.
2. Add hozzá a Google-fiókodat, és kapcsold be a **Naptárak** opciót.
3. Az első szinkron után a meetingek megjelennek a GDesk menüsorán.

Ha a GDesk nem talál Google-naptárat, egyszer szól egy értesítéssel, a menüsori menüben pedig
megjelenik a **Google-fiók hozzáadása a Naptárhoz…** pont, ami megnyitja az Internetes fiókokat.
A Meet-linket az esemény URL-jéből, helyszínéből vagy leírásából szedi ki.

## Gyorsbillentyűk

| Billentyű | Művelet | Hatókör |
|---|---|---|
| ⌥⌘M | Mikrofon ki/be | Globális |
| ⌥⌘V | Kamera ki/be | Globális |
| ⌥⌘J | Csatlakozás a következő meetinghez (Meet-linkkel, 15 percen belül kezdődik) | Globális |
| ⌥⌘K | Gyorskereső | Globális |
| ⌘1 – ⌘5 | Naptár, Levelek, Chat, Meet, Drive | Appon belül |
| ⌘K | Gyorskereső | Appon belül |
| ↩ / ⌘↩ | Beszélgetés megnyitása / külön ablakban (a gyorskeresőben) | Appon belül |
| ⇧⌘O | Az aktuális beszélgetés külön ablakban | Appon belül |
| ⌥⌘D | Meet külön ablakban / vissza a mini panelbe | Appon belül |
| ⇧⌘W | Meet bezárása | Appon belül |
| ⌘R | Újratöltés | Appon belül |
| ⌘[ / ⌘] | Vissza / Előre | Appon belül |
| ⌘+ / ⌘− / ⌘0 | Nagyítás / kicsinyítés / eredeti méret | Appon belül |
| ⌃⌘F | Teljes képernyő | Appon belül |
| ⌘0 | Vissza a főablakhoz (egy másik GDesk-ablakból) | Appon belül |

A globális billentyűk akkor is működnek, ha épp egy másik app van előtérben.

## Adatvédelem

- Nincs hibajelentés, követés, és saját szerver sincs.
- A GDesk a Google-lel beszél (maguk a webappok, a Gmail olvasatlan-feedje és az értesítések
  profilképei), meg a GitHub API-val a frissítéskereséshez.
- **A névtelen használati statisztika alapból ki van kapcsolva.** Az első indítás után kb. 30
  másodperccel a GDesk egyszer megkérdezi, hogy küldheti-e, és többet nem kérdez. Ha igent mondasz,
  naponta egy kérést küld a [GoatCounternek](https://www.goatcounter.com/), benne csak az app és a
  macOS verziójával (pl. `app/0.3.1/macos-26.1`). Se fiók, se név, se gépnév, se nyelvi beállítás,
  se cookie, se olyan azonosító, ami összekötné a napokat. A menüsori menüben a **Névtelen
  használati statisztika küldése** ponttal bármikor ki- vagy bekapcsolhatod.
- A weboldal (GitHub Pages) is GoatCounterrel számolja a látogatásokat: cookie és személyes adat nélkül.
- A naptárat helyben olvassa az EventKiten keresztül, semmit nem tölt fel.
- A Google-munkamenet az app saját WebKit-adattárában van, a Macen.
- A rendszernaplóban (`log stream`) az üzenetek tartalma, a nevek és a fájlnevek privátként vannak
  jelölve, így nem látszanak a sima logban.

## Fordítás forrásból

Az Xcode Command Line Tools kell hozzá (`xcode-select --install`), a teljes Xcode nem.

```sh
./scripts/make-cert.sh
./build.sh run
```

A `make-cert.sh`-t elég egyszer futtatni: létrehoz egy helyi, saját aláírású kódaláíró identitást
„GDesk Dev” néven. A stabil identitás miatt a macOS-engedélyek (kamera, mikrofon, naptár,
képernyőfelvétel) újrafordítás után is megmaradnak. A `./build.sh` elkészíti a `build/GDesk.app`-ot, a
`run` paraméterrel el is indítja.

A CI-ban futó ellenőrzések (a beágyazott JavaScript szintaxisa, ad-hoc aláírt build) helyben is futtathatók:

```sh
python3 -I tests/check_js.py
GDESK_SIGN_IDENTITY=- ./build.sh
```

A pull requesteken CodeQL és egy guard is fut: gitleaks titokkeresés, GitHub noreply címek a commitok
metaadataiban, és ha a `Sources/` változik, a README frissítése mindkét nyelven. Ha semmi látható nem
változott, tedd rá a `no-readme` címkét. Biztonsági hibák bejelentése: [SECURITY.md](SECURITY.md).

Kiadáshoz futtasd a `./scripts/release.sh`-t. A verziót a `Resources/Info.plist`-ből veszi, lefordítja
az appot, elkészíti a `dist/GDesk-<verzió>.zip` és `dist/GDesk-<verzió>.dmg` fájlt, és frissíti a
verziót meg az SHA-256-ot a mellette lévő `homebrew-tap` klón `Casks/gdesk.rb` fájljában (az útvonal a
`GDESK_TAP` változóval írható felül).

## Hogyan működik

- Minden szolgáltatás saját `WKWebView`-ban fut. Közös, tartós webes adattárat használnak, ezért egy
  bejelentkezés mindegyikre érvényes.
- A Chat-értesítések magától a Chattől jönnek: a GDesk lecseréli az oldal Web Notification API-ját, és
  minden értesítésből natívat csinál. Kis, oldalba injektált figyelők nézik a Chat oldalsávján az
  olvasatlan beszélgetéseket, a meeting-chateket és az állapotodat.
- A levél-értesítések és a Levelek jelvénye a Gmail Atom-feedjéből jönnek, percenként lekérdezve a
  meglévő munkamenettel, így akkor is működnek, ha a Levelek fül éppen alszik.
- A hívásállapotot a Meet és a Chat WebRTC-kapcsolataiból ismeri fel; a mikrofont és a kamerát a Meet
  saját gombjaival kapcsolja.
- A menüsori meetingek és emlékeztetők az EventKitből jönnek, ahogy fent leírtuk.
- Az oldalba injektált szkriptek csak `google.com` alatti, `https` oldalakról küldhetnek üzenetet az
  appnak, a kamerát és a mikrofont pedig csak a Meet, a Chat és a Gmail kapja meg automatikusan.

## Korlátok

- **Privát WebKit API.** A képernyőmegosztás a `WKWebView`-ban a WebKit privát
  `_webView:requestDisplayCapturePermissionForOrigin:…` delegate-metódusát használja. Egy későbbi
  macOS-frissítés elronthatja.
- **A Google változtathat a felületen.** Az oldalba injektált figyelők a Chat, a Gmail és a Meet
  jelenlegi felületére épülnek. Ha a Google átalakítja őket, az értesítések, a piros pötty, az
  állapotszinkron vagy a némított csatlakozás leállhat, amíg a GDesk frissítést nem kap.
- **Nincs notarizálva.** A Homebrew-s telepítés ezt elintézi; DMG-ből telepítve a macOS az első
  indítás előtt egyszer rákérdez.
- Csak az elsőként bejelentkezett Google-fiókot (`/u/0/`) használja.

## Jogi nyilatkozat

A GDesk független, nyílt forráskódú projekt, semmilyen kapcsolatban nem áll a Google LLC-vel, és a
Google nem támogatja vagy szponzorálja. A Google, a Google Workspace, a Gmail, a Google Naptár, a Google
Chat, a Google Meet és a Google Drive a Google LLC védjegyei. A macOS az Apple Inc. védjegye.

## Licenc

MIT © 2026 Viktor Falcsik. Lásd: [LICENSE](LICENSE).
