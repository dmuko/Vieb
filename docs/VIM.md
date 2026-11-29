# Vim-näppäimet — suunnitelma

Tila: **luonnos katselmointia varten** · 2026-11-27 · haara `vim-spec`

Natiivi, Vimium-tasoinen näppäimistöohjaus koko selaimeen: verkkosivuille ja
selaimen omiin näkymiin (asetukset, historia, lataukset, kirjanmerkit,
välilehtilista, ⌘K, osoitekenttä, popoverit ja dialogit). Ominaisuus on
kytkimen takana ja oletuksena pois päältä.

## 1. Miksi natiivi eikä Vimium-laajennus

Vimium toimii Searchissa laajennuksena (upstream ROADMAP: *"Vim mode — Vimium
works"*), mutta vain sivun sisällä. Asetuksiin, paneeleihin, välilehtilistaan
ja dialogeihin laajennus ei ylety. Se on tämän työn ydin.

Upstreamin vastaava yritys [driceroland/Search#160](https://github.com/driceroland/Search/pull/160)
suljettiin kolmesta syystä. Suunnitelma välttää ne kaikki:

| #160:n ongelma | Tässä suunnitelmassa |
|---|---|
| Skriptit injektoitiin jokaiselle sivulle ja kehykseen, myös kun ominaisuus oli pois päältä | Käyttäjäskriptejä ei ole lainkaan. Näppäimet luetaan Swiftissä. Sivulle ajetaan koodia vain komennon hetkellä (`evaluateInSearch` / `callInSearch`). Kun ominaisuus on pois, sen hinta on yksi `if`. |
| Vaati macOS 27 SDK:n (suljetut shadow rootit) | Ei uusia SDK-vaatimuksia. Suljetut shadow rootit jäävät v1:n ulkopuolelle. |
| Vimium hoitaa jo saman | Natiivit näkymät hoitaa vain natiivi toteutus. |

Koodi on MIT-lisensoitua, joten #160:n `Vim.swift` (haara `upstream-pr-160`
paikallisesti) kelpaa lähteeksi esimerkiksi vihjeiden suodatukseen ja
kehysten käsittelyyn. Sen arkkitehtuuria (näppäimet JS:ssä) ei kopioida.

## 2. Haastattelun päätökset

| Kysymys | Päätös |
|---|---|
| Missä toimii | Sivut, Asetukset, historia/lataukset/kirjanmerkit, välilehtilista ja ⌘K, dialogit ja popoverit |
| Näppäimistöasettelu | **Kirjoitetun merkin mukaan.** Suomalaisella näppäimistöllä `/` on ⇧7 ja `[` on ⌥8, kuten Vimiumissa. |
| Oletus | Kytkin Settings › Keyboard & Mouse, **oletuksena pois** |
| Tilan näyttö | Pieni merkki ikkunan alakulmassa, vain kun tila ei ole normal |
| Komennot v1 | Perus + Avaaminen (taulukko kohdassa 5). Visual/caret, merkit, `[[ ]]` ja numerotoisto tulevat myöhemmin. |
| Muokattavuus | Tekstikenttä asetuksissa: `map` / `unmap` / `unmapAll` |
| Sivun omat pikanäppäimet | **Vim voittaa aina.** Sivun näppäimet saa käyttöön `i`-tilassa. Sivustokohtaista poissulkulistaa ei tehdä. |
| Vihjemerkit | `sadfjklewcmpgh` (Vimiumin oletus), vaihdettavissa asetuksissa |
| Insert-tila | Alkaa automaattisesti, kun tekstikenttä saa fokuksen. Esc poistuu kentästä. |
| Ehdotuslistat | ⌃J/⌃K ja ⌃N/⌃P liikuttavat valintaa |
| Korostus natiivissa | Oma aksenttiväriin perustuva korostus, ei järjestelmän fokusrengasta |
| Eteneminen | Tämä spec, sen jälkeen vaiheittaiset PR:t (kohta 9) |

**Poikkeama haastattelusta:** näppäinkartoitusten iCloud-synkkaa ei tehdä v1:ssä.
Search synkkaa vain `SharedSettings`-joukon (ICloudSync.swift:96), joka on
yhteinen sopimus iOS-sovelluksen kanssa (SYNC.md). Uusi avain vaatisi
muutoksen molempiin repoihin. Kartoitus tallennetaan paikallisesti
`Store.settings`iin samaan tapaan kuin `ShortcutStore`.

## 3. Tilat

```
            i                         f / F
 INSERT ◀──────── NORMAL ────────────────────▶ HINT
 (pass)  ──Esc──▶   ▲  ▲ ──── Esc / valinta ◀────┘
                    │  │
  kenttä saa fokuksen│  └── Esc (blur)
                    ▼
                 TYPING   (automaattinen insert: tekstikenttä fokuksessa)
```

- **NORMAL**: kartoitetut näppäimet ovat Vimin. Kartoittamattomat menevät
  sivulle tai näkymälle sellaisinaan.
- **TYPING**: tekstikenttä on fokuksessa (`ContentView.caretIn()` /
  `Tab.typing`). Kaikki menee kenttään. Esc poistaa fokuksen (sivulla
  `document.activeElement.blur()`, natiivissa `makeFirstResponder(nil)`) ja
  palauttaa NORMALiin. Ehdotuslistoissa ⌃J/⌃K/⌃N/⌃P toimivat tässäkin tilassa.
- **INSERT** (`i`): kaikki näppäimet menevät sivulle Esciin asti. Näin
  Gmailin ja GitHubin omat pikanäppäimet saa käyttöön.
- **HINT**: vihjeet näkyvät. Kirjaimet suodattavat, Esc peruu ja ⌫ poistaa
  viimeisen merkin.
- **Haku** (`/`) käyttää olemassa olevaa FindBaria (`browser.openFind()`),
  joten omaa tilaa ei tarvita.

⌘-yhdistelmiin ei kosketa missään tilassa. Kaikki nykyiset pikanäppäimet
toimivat kuten ennenkin.

Tilamerkki (`-- INSERT --`, `-- HINT --`, kesken oleva sarja kuten `g`) on
pieni SwiftUI-overlay ikkunan oikeassa alakulmassa. NORMALissa se ei näy.

## 4. Arkkitehtuuri

### 4.1 Yksi koukku, ei uusia monitoreja

Kaikki selainikkunan näppäimet kulkevat jo `ContentView.take(_:)`:n kautta
(App.swift:1933) ennen WebKitiä, SwiftUI:ta ja valikkoja. Koukku lisätään sinne,
modaalien ja sheettien ohituksen jälkeen ja ennen ⌘-switchiä:

```swift
if prefs.vimKeys, let handled = vim.take(event, surface: vimSurface()), handled { return nil }
```

Kun `prefs.vimKeys` on pois, mitään muuta ei ajeta. Erillisillä
monitoreilla on omat koukkunsa:
`Little.swift:256` (pienet ikkunat), `Launcher.swift:242` ja
`LinkChooserPanel.swift:225`. Niihin lisätään sama yksirivinen kutsu.

### 4.2 Uudet tiedostot

| Tiedosto | Vastuu |
|---|---|
| `Vim.swift` | `VimKeys`: tila, sarjapuskuri (`gg`, `yy`, `gt`), aikakatkaisu, kartoitustaulu, komentojen ajo. Puhdas logiikka, joten se on yksikkötestattava ilman ikkunoita. |
| `VimMap.swift` | Kartoitustiedoston jäsennys (`map`/`unmap`/`unmapAll`, kommentit `"` ja `#`), Vimiumin komentonimet ↔ omat toiminnot, virheet rivinumeroineen |
| `VimPage.swift` | Sivulla ajettavat skriptit: vieritys, vihjeet, `gi`. Ajetaan pyydettäessä `Web.world`issa. |
| `VimSurface.swift` | Natiivien näkymien protokolla ja SwiftUI-korostusmodifieri (4.5) |
| `VimBadge.swift` | Tilamerkki ja `?`-ohjeikkuna |

Olemassa oleviin tiedostoihin tulee vain kytkentöjä: koukku `take()`:ssa,
`Preferences.vimKeys`, asetusrivit ja `VimList`-kytkennät paneeleihin.
Näin upstreamin muutokset on helppo yhdistää forkkiin.

### 4.3 Näppäimen lukeminen

- Näppäin on `event.characters` eli asettelun tuottama merkki. Siihen sisältyvät
  ⇧ ja ⌥, joten suomalaisella näppäimistöllä ⇧7 → `/` ja ⌥8 → `[`.
- Jos ⌘ on pohjassa, Vim ohittaa tapahtuman aina.
- ⌃ + kirjain luetaan `KeyCombo`n kautta, eli `<c-j>`.
- Erikoisnäppäimet saavat nimen keyCodesta (`<esc>`, `<cr>`, `<space>`,
  `<bs>`, `<tab>`), kuten `KeyCombo` jo tekee (Shortcuts.swift:45).
- Kuolleet näppäimet (`¨`, `´`, `^`) odottavat yhdistelmää. `^` saadaan
  vasta toisella painalluksella. Tämä hyväksytään, ja käyttäjä voi
  kartoittaa toisen näppäimen.
- Ei-latinalaiset asettelut (venäjä, heprea) eivät kuulu v1:een.
  `KeyLayout` ei käännä muuntimettomia näppäimiä (KeyLayout.swift:97). Myöhemmin
  `KeyLayout`iin voi lisätä plain-version.

### 4.4 Sivut

Sivulle ei injektoida mitään pysyvää. Jokainen komento on yksi kutsu:

- **Vieritys** (`j k h l d u gg G`): `callInSearch` ajaa pienen funktion, joka
  vierittää aktiivista vieritettävää elementtiä (lähimmän
  fokusoidun/klikatun vieritettävän esivanhemman, muuten suurimman näkyvän
  vieritettävän elementin, muuten ikkunan). Pohjana on `PageScripts.scroll`
  (PageHands.swift:386). Pidetty `j` toistuu `isARepeat`-tapahtumina, ja
  vieritys on sileää (`behavior: 'smooth'` vain ensimmäisellä painalluksella).
- **Vihjeet** (`f F`): yksi kutsu kerää ehdokkaat (`PageScripts.helpers`:n
  `SEL` + `visible()`) ja piirtää merkit suljettuun shadow rootiin samalla
  z-indeksillä kuin ⇧⌘H-tila (Curtain.swift:425). Swift pitää vihjetilan, ja
  jokainen kirjain on yksi `callInSearch('filter', …)`. Valinta klikataan
  oikealla hiirellä `PageHands.click`illä (PageHands.swift:409), jotta
  sivu näkee aidon klikkauksen ja zoom toimii. `F` avaa linkin taustavälilehteen
  `href`in kautta. Kehykset: pääkehys ja saman alkuperän iframet v1:ssä,
  ristialkuperäiset myöhemmin (#160:n kehyskoodi on mallina).
- **`gi`**: fokusoi ensimmäisen näkyvän kirjoitettavan kentän. `Forms.swift`in
  `focusin` vaihtaa tilan TYPINGiin itsestään.
- **Insert-tunnistus**: `Tab.typing` (Forms.swift:56) on jo olemassa, eikä se
  vaadi uutta skriptiä.
- Sivut, joilla `Web.world`-skriptit eivät toimi (PDF, laajennussivut):
  vieritys tehdään natiivisti vierityspyörätapahtumilla ja vihjeet
  ohitetaan.

### 4.5 Natiivit näkymät

Asetukset, historia, lataukset ja kirjanmerkit ovat välilehtiä pääikkunassa
(InternalPages.swift). Kaikki ovat SwiftUI:n `ScrollView` + `LazyVStack`,
eikä niissä ole valintatilaa. Siksi tehdään yksi yhteinen malli:

Yhteinen malli on luokka `VimList` (Vim.swift), ei protokolla: näkymä
omistaa sen (`@StateObject`) ja kertoo sulkeumilla, mitä sillä on.

```swift
@MainActor final class VimList: ObservableObject {
    var tab: Tab.ID?                      // välilehti, jossa näkymä on
    @Published var selected: String?      // korostettu rivi id:nä
    var rows: () -> [String]              // näkyvät rivit järjestyksessä
    var section: (Int) -> Void            // h / l
    var activate: (String) -> Bool        // Return riville, jolla ei ole tavallista säädintä (taitos, avattava sivu)
    var find: (() -> Void)?               // /, kun näkymällä on oma hakukenttä
    var openInNewTab: ((String) -> Void)? // O
    var address: (String) -> URL?         // yy
    var remove: ((String) -> Void)?       // dd; kun asetettu, d on dd:n alku
}
```

Näkymä rekisteröi listan `browser.vim.register(_:)`illa, kun se ilmestyy,
ja `letGo()` vapauttaa sulkeumat, kun se katoaa. `VimKeys.list` on
etualan välilehden lista. Rivit merkitään `.vimRow(id, in: list)`illa.
Se piirtää korostuksen (aksenttivärin heikko tausta ja reunus, sama
molemmissa teemoissa) ja välittää rivin säätimille painalluksen
ympäristöarvona (`\.vimPress`). Jokainen rivi tarkkailee listaa itse, joten
näppäin piirtää uudelleen vain kaksi riviä eikä koko paneelia. Syvällä
piirretyt rivit (kirjanmerkkipuu) lukevat listan ympäristöstä (`\.vimList`,
`.vimRow(id)`). Säädin kuuntelee sitä
`.onVimPress { … }`illa: `Switch` vaihtaa, `Segmented` ja `Pictures`
siirtyvät seuraavaan vaihtoehtoon, `Pill` painaa itseään. Vain rivin
ensimmäinen säädin ottaa painalluksen, joten kahden napin rivillä Return
ei paina molempia. Näkymä vierittää valitun rivin näkyviin
`ScrollViewReader`illa.

Sivua vierittävät komennot kulkevat listassa: `j/k` rivi, `d/u` viisi
riviä, `gg/G` ensimmäinen ja viimeinen, `h/l` osio. Kun osiolla ei ole
rivejä (Extensions, AI, What's New), `j/k` vierittävät sitä kuten ennen.
`/` on sivun oma haku (`Browser.openFind`, sama kuin ⌘F).

`VimKeys` kysyy `vimSurface()`:lta,
mikä näkymä on päällimmäisenä, tässä järjestyksessä: dialogi/sheet → popover
→ ⌘K / osoitekenttä → välilehtilista (jos fokuksessa) → sisäinen sivu → verkkosivu.

| Näkymä | Näppäimet |
|---|---|
| **Asetukset** | `j/k` rivi, `h/l` osio, `gg/G`, `/` hakukenttä (nykyinen ⌘F), `<cr>`/`<space>` (`<space>` vain, kun se ei ole leader, kohta 11.2) vaihtaa kytkimen tai avaa valinnan, `Esc` poistaa valinnan. Vim-tilassa hakukenttä ei ota näppäimiä avattaessa; Return hakukentässä palauttaa näppäimet ensimmäiseen löydettyyn riviin. Advanced-taitos on oma rivinsä. Usean rivin asetuksessa jokainen rivi on oma rivinsä. |
| **Historia, lataukset, kirjanmerkit** | `j/k`, `u` viisi riviä ylös, `gg/G`, `/` haku, `<cr>` avaa tässä välilehdessä, `O` avaa uuteen välilehteen, `yy` kopioi osoitteen, `dd` poistaa (kirjanmerkkikansio, jossa on jotain, kysyy ensin), `h/l` sulkee/avaa kansion tai siirtyy kansioon ja sieltä ulos (kirjanmerkit). Listoissa, joista voi poistaa, `d` on `dd`:n alku eikä enää puoli sivua. Latauksissa `<cr>` avaa tiedoston (käynnissä oleva tauotetaan, jatketaan tai yritetään uudelleen), `O` näyttää sen Finderissa, `dd` poistaa listalta (tiedosto jää) tai peruu käynnissä olevan. Vim-tilassa hakukenttä ei ota näppäimiä avattaessa. |
| **Välilehtilista** (sivupalkki tai ylärivi) | `gs` siirtää näppäimet listaan (sivun välilehti korostettuna, tilamerkissä `-- TABS --`, piilotettu sivupalkki liukuu esiin), sitten `j/k` (ylärivissä myös `h/l`), `gg/G` päihin, `<cr>`/`<space>` valitsee, `x` tai `dd` sulkee, `p` kiinnittää/irrottaa, `yy` kopioi osoitteen, `Esc` palaa sivulle. Sivupalkissa `h`/`l` vaihtavat spacen, ja korostus siirtyy uuden spacen etualan välilehteen (kohta 10). Muu näppäin poistuu listasta ja toimii tavalliseen tapaan. Järjestys on piirtojärjestys: sivupalkissa kiinnitysruudut, kiinnitysrivit (taitetun kansion sisältö pois), ryhmät ja muut (`VimKeys.tabOrder`). |
| **⌘K ja osoitekenttä** | ⌃J/⌃K/⌃N/⌃P → `browser.walk(±1)`, kirjaimet kirjoittuvat normaalisti |
| **Välilehtivaihdin (⌃Tab)** | `h/j/k/l` samalla pidettävällä näppäimellä (⌃) kuin nuolet (`TabSwitcher.move`) |
| **Popoverit** (sivustokortti, latauskelluke) | `j/k` rivit, `<cr>`/`<space>` painaa rivin tai vaihtaa sen kytkimen, `Esc` sulkee. Kortit eivät ota näppäimistöä, joten ne lainaavat listansa `VimKeys.lend`illä pääikkunan koukulle niin kauan kuin ne ovat auki. Sivustokortti on yleensä auki osoitteen muokkauksen aikana, jolloin kirjaimet kuuluvat osoitteelle: silloin `⌃J/⌃K` (`⌃N/⌃P`) kulkevat rivejä ja Return painaa valitun rivin. Zoom-rivillä `h/l` loitontaa ja lähentää, Return palauttaa koon; `l` avaa yhteys- ja lupanäkymän, `h` palaa. Latauskelluke saa samat näppäimet kuin Lataukset-sivu (`O`, `yy`, `dd`). |
| **Dialogit** (NSAlert, sheetit) | `j/l` sytyttää seuraavan painikkeen ja `k/h` edellisen (lukujärjestyksessä: ylhäältä alas, vasemmalta oikealle), Return painaa sytytetyn, `Esc` peruu kuten ennenkin. Return siirretään painikkeiden `keyEquivalent`illä, joten korostus on järjestelmän oma oletuspainike. Dialogi, jossa kursori on kentässä tai jossa on lista (avaus- ja tallennuspaneelit), pitää näppäimensä (`VimDialog`). |

## 5. Komennot (v1)

Nimet ovat Vimiumin, jotta Vimium-konfiguraation `map`-rivit voi liittää
sellaisinaan.

**Perus**

| Näppäin | Vimium-komento | Toteutus |
|---|---|---|
| `j` `k` | scrollDown / scrollUp | VimPage scroll, 60 pt |
| `h` `l` | scrollLeft / scrollRight | VimPage scroll |
| `d` `u` | scrollPageDown / scrollPageUp | puoli näkymää |
| `gg` `G` | scrollToTop / scrollToBottom | |
| `f` `F` | LinkHints.activateMode / activateModeToOpenInNewTab | VimPage hints |
| `K` `gt` | nextTab | `browser.step(1)` |
| `J` `gT` | previousTab | `browser.step(-1)` |
| | | Välilehdet sivupalkissa: `J` alempi välilehti (nextTab) ja `K` ylempi (previousTab), kuten j/k Vimissä. `gt`/`gT` eivät muutu. |
| `g0` `g$` | firstTab / lastTab | `browser.select(index:)` |
| `x` | removeTab | `browser.closeFront()` |
| `X` | restoreTab | `browser.reopen()` |
| `t` | createTab | `browser.launch()` |
| `yt` | duplicateTab | `browser.duplicate()` |
| `H` `L` | goBack / goForward | `browser.back()` / `forward()` |
| `r` | reload | `browser.reload()` |
| `/` | enterFindMode | `browser.openFind()` |
| `n` `N` | performFind / performBackwardsFind | `browser.look(forward:)` |
| `yy` | copyCurrentUrl | `browser.copyAddress()` |
| `gi` | focusInput | VimPage |
| `i` | enterInsertMode | INSERT |
| `?` | showHelp | VimBadge: nykyinen kartoitus ryhmiteltynä |
| `gs` | *(oma)* focusTabList | välilehtilistan fokus (`VimKeys.tabCursor`) |
| `p` (vain listassa) | togglePinTab | kiinnittää tai irrottaa listassa korostetun välilehden |
| `gn` `gp` | *(oma)* nextSpace / previousSpace | `browser.stepSpace(±1)` (kohta 10) |
| `<leader>s` | *(oma)* spaceMenu | spacet ja niiden tabit kirjainten takana (kohta 11) |
| `<leader>t` | *(oma)* tabMenu | tämän spacen tabit (kohta 11) |
| `<leader><leader>` | visitPreviousTab | edellinen välilehti, toisessakin spacessa (kohta 11) |

**Avaaminen**

| Näppäin | Vimium-komento | Toteutus |
|---|---|---|
| `o` | Vomnibar.activate | `browser.edit()` (⌘L): osoite valittuna, kirjoitus korvaa sen |
| `O` | Vomnibar.activateInNewTab | `browser.launch()` (⌘T) |
| `b` `B` | Vomnibar.activateBookmarks(InNewTab) | `browser.openBookmarksField(newTab:)`: tyhjä kenttä, joka tarjoaa vain kirjanmerkkejä |
| `T` | Vomnibar.activateTabSelection | `browser.summon()` (⌘K) |
| `ge` `gE` | Vomnibar.activateEditUrl(InNewTab) | `browser.editAddress(newTab:)`: nykyinen osoite, kursori sen perässä |
| ⌃J ⌃N / ⌃K ⌃P | *(Vimiumin listanäppäimet)* | `browser.walk(±1)`, kun kursori on osoitekentässä ja lista näkyy; ilman listaa ⌃K jää kentälle (rivin loppu pois) |

Kirjanmerkkikenttä (`b`/`B`) kuuluu välilehdelle, jossa se avattiin, koska
tyhjän välilehden kenttä näkyy ilman `editing`-tilaa. Ennen kahta kirjainta
kirjanmerkit tulevat tallennusjärjestyksessä (yksi kirjain rajaa nimen sanan
tai osoitteen alkuun), sen jälkeen osoitekentän omalla haulla. Ensimmäinen
rivi on valmiiksi valittu, joten Return avaa sen, ja yksi Esc sulkee kentän
(muualla Searchin Esc vapauttaa ensin valitun rivin).

Sarjan aikakatkaisu on 1 s. `g` jää tilamerkkiin näkyviin, kunnes sarja
valmistuu tai aikakatkaisu umpeutuu.

## 6. Asetukset

Settings › Keyboard & Mouse, uusi ryhmä **Vim keys**:

- **Vim keys** – kytkin, oletus pois (`Preferences.vimKeys`)
- **Link hint characters** – tekstikenttä, oletus `sadfjklewcmpgh` (näkyy vain kun kytkin on päällä)
- **Custom key mappings** – monirivinen kenttä, virheet rivinumeroineen kentän alla
  ```
  " Vimium-yhteensopiva
  map <c-d> scrollPageDown
  unmap x
  ```
- **Show all keys** – avaa `?`-ohjeen

Kartoitukset (`VimMappings`, `Preferences.vimMappings`, avain `vim.maps`)
luetaan kirjoitettaessa. `let mapleader = ","` vaihtaa leaderin (kohta 11.7): jokainen rivi muuttaa edellisten päälle
(`unmapAll` tyhjentää kaiken siihen asti), ymmärtämätön rivi näkyy kentän
alla numeroineen ja muut rivit pätevät silti. Komennon nimi luetaan myös
väärillä isoilla kirjaimilla. Vimiumin optiot (`count=3`), `<a-…>` ja
`<m-…>` sekä `<esc>` ovat virheitä. Kartoitukset tulevat listojen ja
sivupalkin oletusten päälle (`d` → `dd` listoissa). `togglePinTab`
kiinnittää etualan välilehden, ja välilehtilistassa (`gs`) korostetun.
Return riville Edit vie kursorin kenttään, Esc palauttaa näppäimet.

Jokaisesta rivistä tehdään `SettingsItem` (SettingsIndex.swift), jotta asetusten
haku löytää ne. Lisäksi CHANGELOG-rivi kohtaan Unreleased.

## 7. Testaus

- **Yksikkötestit** (`Tests/SearchTests/VimTests.swift`, `swift test`): sarjat ja
  aikakatkaisu, tilasiirtymät, kartoitusjäsennin (virheet ja `unmapAll`),
  suomalaisen asettelun merkit (`/` ⇧7:stä, `[` ⌥8:sta) synteettisillä
  `NSEvent`eillä.
- **Probe-testit** (`Tests/vim_*.py`, ajetaan buildatulla sovelluksella kuten
  muutkin): pois päältä mitään ei tapahdu; vieritys; vihjeet ja valinta;
  välilehtikomennot; insert-tila kentässä ja Esc; ⌘-näppäimet koskemattomia;
  asetusten j/k; historian `dd`.
- Käsin: Gmail, GitHub, YouTube, Google Docs (contenteditable), PDF ja jaettu
  näkymä (komennot menevät korostettuun ruutuun).

## 8. Riskit ja avoimet kysymykset

1. **Upstream ei ota tätä vastaan** (ROADMAP: not planned). Työ jää forkkiin.
   Muutokset pidetään omissa tiedostoissaan, jotta `git merge upstream/main`
   pysyy kivuttomana.
2. **`gs` välilehtilistan fokukselle** on oma keksintö, koska Vimiumissa vastaavaa ei ole.
   Vaihtoehto on `T` (⌘K) ainoana tapana valita välilehti näppäimistöllä.
3. **SwiftUI-korostus ilman oikeaa fokusta** ei näy VoiceOverille. Se on
   hyväksytty valinta, mutta `accessibilityAddTraits(.isSelected)` lisätään silti.
4. **Ristialkuperäiset iframet ja suljetut shadow rootit** puuttuvat v1:n vihjeistä.
5. **Vim voittaa aina:** Gmailissa `j/k` vierittää eikä liiku viestilistassa,
   ellei käyttäjä paina `i`. Jos tämä alkaa haitata, sivustokohtainen
   poissulku on helppo lisätä myöhemmin.
6. **Sivustokortti ei ota näppäimistöä.** Ratkaistu lainaamalla kortin lista
   pääikkunan koukulle (`VimKeys.lend`). Koska osoite on yleensä
   muokattavana kortin ollessa auki, rivejä kuljetaan silloin ⌃J/⌃K:lla.

## 9. Vaiheet

Jokainen vaihe on oma PR `dmuko/Vieb`iin, ja jokainen jättää sovelluksen
toimivaksi kytkin pois päältä.

| # | PR | Sisältö |
|---|---|---|
| 1 | Spec | Tämä dokumentti |
| 2 | Ydin | `Vim.swift`, koukku `take()`:ssa, kytkin, tilamerkki, vieritys, välilehti-, historia- ja hakukomennot, `yy`, `r`, `i`/Esc, `?`. Yksikkö- ja probe-testit. |
| 3 | Vihjeet | `f` `F` `gi`, vihjemerkkiasetus |
| 4 | Avaaminen | `o O b B T ge gE`, ⌃J/⌃K/⌃N/⌃P ehdotuslistoissa |
| 5 | Natiivikehys + Asetukset | `VimList`, `.vimRow`, Settings-sivu |
| 6 | Paneelit | Historia, lataukset, kirjanmerkit |
| 7 | Välilehdet ja popoverit | `gs`, välilehtilista, ⌃Tab-vaihdin, sivustokortti, latauskelluke, dialogit |
| 8 | Kartoitukset | `map`/`unmap`-kenttä, Vimium-nimet |
| 9 | Spacet | `gn`/`gp`, `h`/`l` välilehtilistassa (kohta 10) |
| 10 | Leader | `<leader>`, which-key-vihje, `<leader> s` ja `<leader> t` -valikot, `<leader><leader>` (kohta 11) |

## 10. Spacet (vaihe 9)

Tila: **hyväksytty** · 2026-11-29 · päätökset kohdassa 10.5

Spacesta toiseen pääsee nyt ⌃1–⌃9:llä, pyyhkäisyllä ja Settings ›
Shortcuts › Next/Previous Space -komennoilla, joilla ei ole oletusnäppäintä.
Vim-näppäimillä spacea ei voi vaihtaa ollenkaan. Tämä vaihe lisää kaksi
komentoa ja antaa välilehtilistan `h`/`l`:lle uuden tehtävän.

### 10.1 Komennot

| Näppäin | Komento | Toteutus |
|---|---|---|
| `gn` | *(oma)* nextSpace | `browser.stepSpace(1)` |
| `gp` | *(oma)* previousSpace | `browser.stepSpace(-1)` |

- Vimiumissa spaceja ei ole, joten nimet ovat Searchin omia kuten
  `focusTabList`. Niitä voi kartoittaa (`map <c-l> nextSpace`).
- `stepSpace` on sama kuin Next/Previous Space: järjestys on spacevalikon,
  päissä pysähdytään kuten pyyhkäisyssä, ja kun profiilit ovat samassa
  ikkunassa, mukana ovat kaikkien profiilien spacet. Vaihto liukuu kuten
  ⌃1–⌃9:llä (`goToSpace`), ja Reduce Motion vaihtaa heti.
- Kun spacet ovat pois päältä (`prefs.usesSpaces`), `gn`/`gp` eivät tee
  mitään. Näppäin kuitenkin syödään, ettei `n` jää sivulle.
- `g`-alkuisissa oletuksissa (`gg gt gT g0 g$ gi ge gE gs`) eikä Vimiumin
  oletuksissa ole `gn`:ää eikä `gp`:tä, joten ristiriitoja ei synny.
- Ohjeessa (`?`) komennot ovat Tabs-ryhmässä: "Next space" ja "Previous space".
- Pidettyinä komennot eivät toistu, koska jokainen vaihto liukuu.

**Korjaus samalla:** sarjan viimeisen näppäimen toisto ajaa nyt
näppäimen yksinään. Kun `gn`:n `n` pidetään pohjassa, toistot ajaisivat
`performFind`in, koska `n` toistuu. Samasta syystä pidetty `gt` ei toistu
`nextTab`ina. Korjauksessa `VimKeys` muistaa näppäimen, jolla sarja
valmistui. Saman keyCoden `isARepeat` toistaa sarjan komennon, jos se
toistuu (`gt`), ja muuten syödään (`gn`).

### 10.2 Välilehtilista (`gs`)

**Sivupalkissa** `h` vie edelliseen spaceen ja `l` seuraavaan. Suunta on
sama kuin spacejen järjestys ja pyyhkäisy. Nyt `h`/`l` kulkevat listaa
kuten `k`/`j`, mutta sivupalkissa se on turhaa, koska `j`/`k` tekevät jo saman.

- Näppäimet pysyvät listassa: vaihdon jälkeen korostus on uuden spacen
  etualan välilehdessä (jaetussa näkymässä parin ensimmäisessä). Toteutus on
  kokonaan `Vim.swift`issä: `VimKeys` tilaa `browser.$spaceID`:n, ja kun
  space vaihtuu `tabCursor.id`:n ollessa asetettu, korostus siirtyy
  `tabOrder`in etualan välilehteen tai ensimmäiseen. Jos tyhjässä spacessa
  ei ole yhtään riviä, lista suljetaan.
- Liu'un aikana uuden spacen rivit piirretään vain katseltaviksi
  (`vimTab(live: false)`), joten korostus näkyy vasta, kun space on
  laskeutunut. Liu'un aikana (`spaceComing != nil`) `j/k/gg/G/x/p/Return` eivät
  tee mitään, jotta ne eivät osu lähtevän spacen välilehtiin. `h`/`l` toimivat,
  ja `stepSpace` laskee jo `spaceComing`ista.
- Taitettu sivupalkki pysyy esillä (`peekedForTabs`) ja painuu takaisin vasta,
  kun näppäimet lähtevät listasta.
- `gn`/`gp` toimivat listassa samoin kuin `h`/`l` eivätkä sulje listaa.
- Päissä mitään ei tapahdu. Kun spacet ovat pois, `h`/`l` kulkevat listaa
  kuten ennen.
- Kun profiilit ovat samassa ikkunassa ja `h`/`l` ylittää profiilin rajan,
  ikkuna vaihtuu (`Browsers.join`). Tilan omistaa ikkunakohtainen `VimKeys`,
  joten vanhan ikkunan lista suljetaan ja uuden ikkunan `VimKeys` avaa
  listansa (`enterTabs`). Tämä on toteutuksen ainoa epävarma kohta. Jos
  siirto ei toimi siististi, v1:ssä lista suljetaan profiilin rajalla.

**Ylärivissä** `h`/`l` kulkevat edelleen välilehtiä, koska rivi kulkee
vasemmalta oikealle. Spacen vaihtavat siellä `gn`/`gp`, jotka eivät
sulje listaa.

Komennot kulkevat `walkTabs`in kautta kuten nyt. `scrollLeft`/`scrollRight`
tarkoittavat sivupalkissa spacen vaihtoa, joten `unmap h` vie myös listan
`h`:n, kuten `unmap j` vie jo nyt listan `j`:n.

### 10.3 Muutokset

- `Vim.swift`: `nextSpace`/`previousSpace` (`VimCommand`, oletukset,
  ohjeteksti, ryhmä), `walkTabs`in sivupalkkihaara, `$spaceID`-tilaus,
  liu'un aikainen esto ja sarjan toistokorjaus.
- `docs/VIM.md`: komentotaulukko (kohta 5) ja välilehtilistan rivi (4.5).
- `CHANGELOG.md`: rivi kohtaan Unreleased.
- Muihin tiedostoihin ei tarvita muutoksia.

### 10.4 Testit

- **VimTests**: `gn`/`gp` oletuksissa molemmissa asetteluissa ja kartoitettavissa
  nimellä. Toistokorjaus: `g`,`n` ja sitten `n`:n toisto ei anna
  `performFind`ia, ja `g`,`t` ja `t`:n toisto antaa `nextTab`in.
- **vim_keys.py** (kaksi spacea, bench `spaces`/`space`): `gn` vie seuraavaan
  ja `gp` takaisin. Viimeisessä spacessa `gn` ei tee mitään. Kun spacet ovat
  pois, `gn` ei vaihda välilehteä eikä hae. Sivupalkissa `gs` ja `l`: space
  vaihtuu, `tabCursor` on uuden spacen etualan välilehdessä ja lista pysyy
  auki. `h` palaa, ja Esc sulkee listan. Ylärivissä `gs` ja `l` kulkevat
  välilehteä eteenpäin kuten ennen. Pidetty `gn` ei aja hakua.

### 10.5 Päätökset

1. **Ylärivin `h`/`l`** jäävät välilehdille. Välilehtilistassa ylärivin
   spacen vaihtavat `gn`/`gp`.
2. **`gn`/`gp`** ovat oletusnäppäimet. `g]`/`g[` ja `]s`/`[s` hylättiin,
   koska `[` ja `]` vaativat suomalaisella näppäimistöllä ⌥:n.
3. **`g1`–`g9`** (suoraan tiettyyn spaceen) jätetään pois. Siihen riittää ⌃1–⌃9.

## 11. Leader (vaihe 10)

Tila: **toteutettu** · 2026-11-29 · haara `vim-leader` ·
haastattelun päätökset kohdassa 11.8

Vimin tapaan yksi näppäin, leader, aloittaa omat sarjansa. Oletus on
Space. Ensimmäiset komennot vaihtavat spacea ja välilehteä valikosta,
jossa jokainen rivi on yhden tai kahden kotirivin kirjaimen takana:

```
<leader> s      spacet paneeliin
   j            space "Work" vaihtuu (liukuen), paneeliin sen tabit
   f            tabi "Linear" valitaan, paneeli sulkeutuu
```

### 11.1 Komennot

| Näppäin | Komento | Toteutus |
|---|---|---|
| `<leader>s` | *(oma)* spaceMenu | spacevalikko (11.3) |
| `<leader>t` | *(oma)* tabMenu | tämän spacen tabivalikko (11.3) |
| `<leader><leader>` | visitPreviousTab | edellinen välilehti, toisessakin spacessa (11.5) |

- `visitPreviousTab` on Vimiumin nimi (siellä `^`, joka on suomalaisella
  näppäimistöllä kuollut näppäin, joten sitä ei oteta oletukseksi).
  `spaceMenu` ja `tabMenu` ovat Searchin omia kuten `focusTabList`.
- Ohjeessa (`?`) komennot ovat Tabs-ryhmässä. Leader kirjoitetaan
  ohjeeseen sellaisena kuin se on: Space `␣`:nä (`␣s`, `␣␣`), pilkku `,s`.
- Kun spacet ovat pois (`prefs.usesSpaces`), `<leader>s` avaa suoraan
  tabivalikon, koska spaceja on yksi.

### 11.2 Leader-näppäin

- **Space luetaan nyt Vim-näppäimenä.** `VimKeys.name(of:)` palauttaa
  Spacelle (keyCode 49, ei muuntimia) nimen `<space>`. Kun `<space>` ei
  aloita mitään kartoitusta, `feed` palauttaa `.pass` ja Space vierittää
  sivua kuten ennen. Jos leaderiksi vaihdetaan esim. `,`, Space toimii
  kaikkialla niin kuin nyt.
- **Leader voittaa kaikkialla NORMALissa**: verkkosivuilla, Asetuksissa,
  Historiassa, Latauksissa, Kirjanmerkeissä ja `gs`-välilehtilistassa.
  Listoissa ja `gs`:ssä Space ei enää paina riviä, jos `<space>` aloittaa
  jonkin kartoituksen; Return painaa kuten ennenkin. Tarkistus tehdään
  kartasta (`map.keys.contains { $0.hasPrefix("<space>") }`), joten
  `unmap`-rivit palauttavat Spacen rivien painajaksi.
- Kentässä (TYPING), `i`-tilassa, vihjeiden aikana ja dialogeissa
  (`VimDialog`) Space on ennallaan.
- **Leader ei vanhene.** Sarjan 1 sekunnin aikakatkaisu (`expire()`) ei
  koske sarjaa, joka alkaa leaderilla: se odottaa seuraavaa näppäintä tai
  Esciä. Pidetyn leaderin toistot (`isARepeat`) syödään.
- Tilamerkissä kesken oleva leader näkyy kuten `g`: `␣`.

### 11.3 Valikot

Valikko on uusi tila `VimKeys.menu: VimMenu?` (`@Published`) samaan tapaan
kuin `hinting`. Kun valikko on auki, kaikki näppäimet ovat sen:

| Näppäin | Spacevalikossa | Tabivalikossa |
|---|---|---|
| merkin kirjain | vaihtaa spaceen ja avaa sen tabit | valitsee tabin ja sulkee valikon |
| kaksikirjaimisen merkin 1. kirjain | rajaa rivit, joiden merkki alkaa sillä | sama |
| `⌫` | poistaa kirjoitetun kirjaimen | kirjaimen, tai tyhjänä takaisin spacevalikkoon (space ei vaihdu takaisin) |
| `<cr>` | nykyisen spacen tabit | sulkee valikon |
| `<esc>` | sulkee valikon | sulkee valikon; space on jo vaihtunut, joten olet sen etualan välilehdessä |
| ⌘-yhdistelmä | sulkee valikon ja menee eteenpäin | sama |
| muu | ei mitään | ei mitään |

**Spacevalikko** listaa `everySpace`n samassa järjestyksessä kuin `gn`/`gp`
ja ⌃1–⌃9. Kun profiilit ovat samassa ikkunassa, profiilin nimi on pienenä
otsikkona ryhmänsä yllä. Rivillä on merkki, spacen ikoni sen värissä
(`Space.symbol`, `tint`), nimi ja välilehtien määrä. Nykyinen space on
korostettu. Nykyisen spacen kirjain avaa suoraan sen tabit.

**Spacen valinta vaihtaa spacen heti** (`browser.goToSpace`, joka liukuu
kuten ⌃1–⌃9; toisen profiilin space menee `switchSpace(to:)`n ja
`Browsers.join`in kautta). Paneeli vaihtuu saman tien tabivalikoksi, jonka
rivit täyttyvät, kun space on laskeutunut. Toteutus käyttää samaa
`browser.$spaceID`-tilausta kuin `relight()`. Liu'un aikana painetut
kirjaimet odottavat `typed`issä ja suodatetaan, kun rivit tulevat, kuten
vihjeissä ennen piirtoa. Kun profiilin raja ylittyy, valikko siirtyy uuden
ikkunan `VimKeys`ille samalla tavalla kuin `stepSpace` siirtää `gs`-listan.

**Tabivalikko** listaa spacen välilehdet `VimKeys.tabOrder`in järjestyksessä,
eli kuten `gs`-lista ja sivupalkki: kiinnitysruudut, kiinnitysrivit
(taitetun kansion sisältö pois), ryhmät ja muut. Jaettu näkymä on yksi
rivi parin ensimmäisen sivun mukaan. Rivillä on merkki, favicon ja otsikko.
Etualan välilehti on korostettu. Valinta on `browser.select(tab)`.
Tyhjässä spacessa paneeli näyttää "No tabs", ja Esc sulkee sen.

### 11.4 Merkit

Kirjaimet ovat oletuksena `jfkdlsöahg`: ensin etusormet, sitten keski-,
nimettömät ja pikkusormet, lopuksi g ja h. Ensimmäinen rivi on aina `j`.

Vihjeiden `VimKeys.labels` järjestää merkit aakkosiin, joten valikoille
tehdään oma `VimMenu.labels(count:letters:)`, joka pitää järjestyksen:

- Enintään 10 riviä: jokainen saa yhden kirjaimen järjestyksessä.
- Yli 10 riviä: niin monta ensimmäistä riviä kuin mahdollista saa yhden
  kirjaimen, ja loput kirjaimet toimivat kaksikirjaimisten merkkien alkuina
  (`g` → `gj gf gk …`). 11 riville se tarkoittaa yhdeksää yksikirjaimista
  ja kahta merkkiä `gj gf`. Merkit pysyvät prefiksivapaina. Kahdella
  kirjaimella mahtuu 100 riviä, ja sen yli sama toistuu kolmella.
- Kun ensimmäinen kirjain on kirjoitettu, rivit, joihin se ei sovi,
  himmenevät, ja merkin kirjoitettu osa näkyy himmeämpänä.

`ö` luetaan merkkinä `event.characters`ista kuten muutkin.

### 11.5 Edellinen välilehti (`<leader><leader>`)

`VimKeys` muistaa kaksi viimeistä etualan välilehteä spaceineen, eli parit
(space, tab). Ne päivitetään, kun `browser.$activeID` tai `$spaceID`
vaihtuu ja liuku on laskeutunut. Toinen pari on kohde:

- Sama space: `browser.select(tab)`.
- Toinen space: `goToSpace` ja laskeuduttua `select(tab)`.
- Suljettu välilehti tai poistettu space: ei mitään, ja
  `browser.announce("No previous tab")`.

⌃Tab-vaihtimen `recentIDs` ei kelpaa, koska se on olemassa vain, kun
vaihdin on käytössä, ja se on spacekohtainen.

### 11.6 Which-key-vihje

Kun sarja alkaa leaderilla ja seuraavaa näppäintä ei tule 0,4 sekunnissa,
paneeliin tulevat jatkot: kaikki kartan avaimet, jotka alkavat
kirjoitetulla (`s  Spaces`, `t  Tabs in this space`, `␣  Previous tab`,
käyttäjän omat `<leader>`-kartoitukset komentonsa `title`lla). Kun
vihjeen aikana painetaan valikon avaava näppäin, sama paneeli vaihtuu
valikoksi. Nopea `␣ s` ei välähdä vihjettä ollenkaan.

`g`-sarjoille vihjettä ei tehdä tässä vaiheessa. Sama mekanismi sopii
niille myöhemmin.

### 11.7 Kartoitukset

Leader asetetaan kartoituskenttään Vimin rivillä:

```
let mapleader = ","
let mapleader = "<space>"
let mapleader = " "
map <leader>x removeTab
map <leader>b Vomnibar.activateBookmarks
unmap <leader><leader>
```

- `VimMappings.Change` saa tapauksen `.leader(String)`. Hyväksytään yksi
  merkki, `<space>` tai `<c-x>`. ⌥- ja ⌘-näppäimet ja `<esc>` ovat virheitä
  kuten nyt. Lainausmerkit vaaditaan kuten Vimissä.
- `check()` hyväksyy uudet nimet `<leader>` ja `<space>`.
- `applied(to:)` korvaa `<leader>`in leaderilla, mukaan lukien oletukset
  (`<leader>s` → `<space>s`). Kartan avaimet ovat jo merkkijonoja, ja
  `VimSequence.feed` vertaa prefiksejä merkkijonoina, joten `<space>` +
  `s` toimii ilman muutoksia sarjaan.
- **Poikkeama Vimistä:** Vimissä `mapleader` vaikuttaa vain sen jälkeen
  tuleviin riveihin. Tässä viimeinen `let mapleader` pätee kaikkiin
  `<leader>`-avaimiin, myös oletuksiin ja aiempiin riveihin. Näin rivien
  järjestyksellä ei ole väliä, eikä oletusten leader jää vanhaksi.
- Kartoituskentän paikkamerkkiin lisätään rivi `let mapleader = ","`.
  `SettingsIndex`in sanoihin tulevat "leader" ja "which-key".

### 11.8 Haastattelun päätökset

| Kysymys | Päätös |
|---|---|
| Valikon ulkoasu | which-key-paneeli sivun alareunassa keskellä. Toimii samoin sivupalkin, ylärivin ja taitetun sivupalkin kanssa. |
| Spacen ristiriidat | Leader voittaa kaikkialla NORMALissa. Listoissa riviä painetaan Returnilla, ja Spacen sivuvieritys menetetään (`d`/`u` jäävät). |
| Merkit | Vahvimmat sormet ensin: `jfkdlsöahg` |
| Spacen valinta | Space vaihtuu heti, ja tabit tulevat perään. Esc jättää uuden spacen etualan välilehteen. |
| Pitkä lista | Kaksikirjaimiset merkit |
| Lisäkomennot v1:ssä | `<leader>t`, `<leader><leader>`, which-key-vihje ja `map <leader>…` |
| Leaderin asetus | Kartoitusrivi `let mapleader = "…"`, oletus `<space>`. Ei omaa asetusriviä. |
| Tabilistan sisältö | Kuten `gs`-lista (`tabOrder`) |
| Profiilit samassa ikkunassa | Kaikkien profiilien spacet profiilin mukaan ryhmiteltynä |
| Ajoitus | Vihje 0,4 s:n kuluttua, leader ei vanhene. Avatut valikot odottavat aina. |

### 11.9 Muutokset

- **`VimMenu.swift`** (uusi): `VimMenu` (tila: laji `.spaces` / `.tabs(UUID)`,
  rivit, merkit, `typed`), `labels(count:letters:)`, paneelin SwiftUI-näkymä
  ja which-key-vihjeen näkymä.
- **`Vim.swift`**: `<space>` nimissä, kolme komentoa (`VimCommand`, oletukset,
  `title`, ryhmä), leaderin aikakatkaisun ohitus, Spacen painalluksen ehto
  listoissa ja `tabKey`ssä, valikon näppäimet `take()`ssa ennen
  `inserting`-tarkistusta (vihjeiden tapaan), edellisen välilehden muisti,
  `VimLayer` piirtää paneelin.
- **`VimMappings`** (Vim.swift): `let mapleader`, `<leader>` ja `<space>`.
- **`SettingsIndex.swift`**: hakusanat.
- `docs/VIM.md` kohdat 5 ja 6, `CHANGELOG.md` Unreleased.

### 11.10 Testit

- **VimTests**: `name(of:)` antaa Spacelle `<space>`. Ilman leader-kartoitusta
  Space menee `.pass`ina. `let mapleader` -rivit (`","`, `"<space>"`, `" "`)
  ja virheet (`"<a-x>"`, ei lainausmerkkejä). `<leader>` vaihtuu oletuksissa
  ja omissa riveissä, viimeinen `let mapleader` voittaa. `<space>s` →
  `spaceMenu` ilman aikakatkaisua. `labels`: järjestys `j f k …`, 11 riviä →
  9 + `gj gf`, 100 riviä kahdella kirjaimella, prefiksivapaus.
- **VimTests** lisäksi: leader odottaa yli sekunnin ja näyttää jatkot,
  pidetty leader ei ole `<leader><leader>`, Space ei paina listan riviä
  leaderina mutta painaa, kun leader on `,`. Spacevalikko → tabivalikko →
  ⌫ takaisin → tabin valinta, `␣t`, ⌘ sulkee. `␣␣` samassa spacessa ja
  toisesta spacesta takaisin.
- **vim_keys.py** (kaksi spacea, bench `spaces`/`space`): Space on leader ja
  jatkot näkyvät. `␣s` listaa spacet (`j`, `f`), `f` vaihtaa spacen ja
  listaa sen tabit, `j` valitsee tabin. `␣t` ja Esc. `␣␣` palaa edelliseen
  välilehteen toisessa spacessa. `let mapleader = ","`: Space menee sivulle
  ja `,s` avaa valikon.

### 11.11 Avoimet kysymykset

1. **Merkkien vaihto.** v1:ssä `jfkdlsöahg` on kiinteä. Jos sitä halutaan
   muuttaa, luontevin on toinen `let`-rivi (`let menukeys = "…"`)
   kartoituskentässä.
2. **Spacen vieritys verkkosivuilla** menetetään oletuksena. Jos se
   puuttuu, `map <s-space> scrollPageDown` vaatisi `<s-…>`-nimet, joita
   kartoitukset eivät nyt tunne.
3. **Sivujen oma Space** (esim. YouTuben tauko) toimii enää vain
   `i`-tilassa, kuten muutkin Vimin näppäimet (kohta 8.5).
