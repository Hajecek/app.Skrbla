# Detail při přidání transakce

**Proč:** druhý krok přidání je systémový formulář a vypadá jako z jiné aplikace. Jde hlavně o vzhled.

## Co chce uživatel
- První krok (zadání částky) zůstane vzhledově beze změny.
- Předělá se obrazovka, kde se zadávají detaily: název, poznámka, kategorie, datum.

## Přístupy
- **A. Záře kategorie (vybráno):** vzhled detailu uložené transakce. Jednotné a čitelné, vlny v druhém kroku nejsou.
- **B. Vlny a sklo:** navazuje na první krok, text se na pohybu čte hůř.
- **C. Účtenka:** osobité, jinde v aplikaci nic podobného není a k příjmu se nehodí.

## Druhý krok
- Systémová lišta: nahoře zavřít a přepínač výdaj/příjem, dole tlačítko „Uložit“. Nad klávesnicí je „Hotovo“, protože spodní lišta zůstává pod ní.
- Velká částka na záři v barvě kategorie (`CategoryGlow`). Klepnutí na částku vrátí na klávesnici.
- Kategorie jako kolotoč, prostřední ikona je vybraná. Záře při tažení plynule přechází mezi barvami.
- Karta s názvem a poznámkou (víceřádková), pod ní karta s datem a časem.
- Částka je velká, znaménko, haléře a „Kč“ menší; výdaj červeně, příjem zeleně.
- Vždy tmavé, aby se po tmavém prvním kroku displej nerozsvítil.

## Rozhodnutí navržená mimo zadání
- Název je nepovinný; prázdný se uloží jako název kategorie, který je vidět i jako nápověda v poli.
- Návrat na částku zachová zadané číslo. Vzhled prvního kroku se tím nemění.
- S nulovou částkou nejde uložit.
- `ExpenseEditView` dostane stejný vzhled ze stejných prvků, navíc přepínač výdaj/příjem a částku upravitelnou přímo v záhlaví. Řídí se světlým i tmavým režimem.

## Doplněno po první verzi
- Přepínač výdaj/příjem je i při přidávání, znaménko a barva částky se mění s ním; přepne i klepnutí na znaménko.
- Datum: dny projíždějí pod stojícím okénkem, klepnutím na název dne se rozbalí kalendář, čas se nastavuje zvlášť.
- Pod názvem jsou nejčastější názvy z historie; klepnutí doplní název i kategorii.

## Pohyb
- Změna typu: příjem částku nadhodí a mince se k ní sypou, výdaj ji stlačí a mince odletí.
- Obsah při otevření přiletí postupně.
- Uložení: vlna z Dartiqo (`DistortionWavesKit`) stoupá od tlačítka a před ní letí mince v barvě kategorie. Přetočí se, dopadne jako fajfka a částka se napočítá. Výdaj má barvy vln ze zadávání částky, příjem barvy vln z Domů. Na konci mince u příjmu vyletí nahoru, u výdaje odpadne. Klepnutím jde potvrzení zavřít dřív.
- Vlna leží pod krytem soukromí a při odchodu z aplikace hned zmizí, protože je na ní vidět částka.
- Názvy z historie se mění, až když se kolotoč zastaví, aby karty neposkakovaly.
- S omezením pohybu zůstane jen prolnutí a změna barev, mince se neukážou.

## Mimo rozsah
Detail uložené transakce, hlasové přidání, rozdělení útraty, datový model.

## Ověření
iPhone 18 Pro: výdaj i příjem, prázdný název, dlouhá poznámka, velká částka, návrat na částku, úprava ve světlém i tmavém režimu, velké písmo.
