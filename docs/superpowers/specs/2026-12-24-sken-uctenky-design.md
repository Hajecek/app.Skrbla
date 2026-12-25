# Sken účtenky: skener v očích

**Proč:** když se čte účtenka, je na obrazovce jen kolečko a text, někdy i půl minuty. Čekání má vypadat jako opravdový sken a má u něj být maskot.

## Co chce uživatel
- Při probíhajícím skenu je na obrazovce maskot.
- Načítání vypadá jako sken.

## Přístupy
- **A. Skener v očích (vybráno):** maskot v brýlích kouká přes okraj fotky a svítí na ni paprskem, přečtené řádky zůstanou podsvícené. Nejvíc připomíná sken a maskot nezakrývá text.
- **B. Jízda na paprsku:** větší fotka, maskot jezdí na světelné liště. Hravější, ale zakrývá část účtenky.
- **C. Skenovací stroj:** fotka vjede do stroje a vyleze digitální účtenka. Položky přijdou ze serveru až na konci, do té doby by byla prázdná.

## Jak to vypadá
- Skenuje se uživatelova fotka. Když jich je víc, po každém průjezdu se vystřídají.
- Než je fotka připravená, je místo ní prázdná papírová účtenka.
- Paprsek jede dolů a zpátky. Řádky se rozsvítí, když přes ně přejede, a zhasnou před dalším kolem.
- Řádky najde přímo telefon (jen kde text je, ne co v něm stojí). Když je nenajde, jede jen paprsek.
- Dlouhá účtenka se nezmenší na proužek, posouvá se pod paprskem.
- Maskot sleduje paprsek očima, mrká a pohupuje se.
- Pod scénou není žádný text, o průběhu mluví jen maskot a paprsek.
- Když server odpoví, rozsvítí se všechny řádky, maskot se zaraduje a telefon cvakne. Za necelou sekundu se ukážou položky.
- Křížek čtení zruší a vrátí se na začátek.

## Nepovedená účtenka
Scéna zůstane, jen se změní: paprsek zhasne, fotka zešedne a nakloní se, maskot zavrtí hlavou. Pod ním je důvod a dvě tlačítka.

| Co se stalo | Maskot | Tlačítka |
|---|---|---|
| Chyba serveru nebo připojení | křížky v očích, červené brýle | Zkusit znovu (stejná fotka), Vyfotit znovu |
| Fotku nejde otevřít | křížky v očích, červené brýle | Vybrat jinou fotku |
| Špatně čitelná fotka | otazník v oku, žluté brýle | Vyfotit znovu, Projít položky |
| Žádné položky | otazník v oku, žluté brýle | Vyfotit znovu, Přidat položky ručně |

- Bez fotoaparátu je místo „Vyfotit znovu“ „Vybrat jinou fotku“.
- Pokus trvá vždycky aspoň vteřinu, jinak by bez připojení nebylo poznat, že se něco zkusilo.
- Když z fotky nejde přečíst ani částka, zůstane u výdaje ta zadaná.
- Vypršelé přihlášení vrací na začátek, další pokus by nepomohl.

## Rozhodnutí navržená mimo zadání
- Žádná procenta: server průběh čtení neposílá.
- S omezením pohybu maskot stojí, paprsek je uprostřed a jen pulzuje, fotky se prolínají.
- Pro VoiceOver je scéna jeden prvek „Čtu účtenku“.
- Funguje ve světlém i tmavém režimu, u úpravy výdaje může být obrazovka světlá.

## Jak se to postaví
- `ReceiptScanMotion`: kde je paprsek, co je přečtené a která fotka je na řadě. Čistý výpočet z času, s testy.
- `ReceiptScanStage`: rozměry maskota a fotky podle místa na obrazovce, s testy.
- `ReceiptScanPhoto`: zmenšená fotka a řádky textu z Vision. Spojení kousků do řádků s testy.
- `ReceiptScanningView`: kreslení scény. `ScannerMascot` používá obličej a sklo vizoru z `Costumes`.
- `ReceiptProblem`: proč se účtenka nepřečetla, text a tlačítka pod scénou. Rozlišení důvodů s testy.
- `ReceiptScanView`: místo kolečka ukáže novou scénu, čtení na serveru se nemění a na hledání řádků nečeká.

## Mimo rozsah
Focení, výběr fotky, kontrola položek, server.

## Ověření
- Testy: paprsek začíná nahoře a nikdy neskočí, řádky se svítí až po přejetí, fotky se střídají, jedna fotka se neposouvá do strany, dlouhá účtenka zůstane čitelně široká, na nízké ploše se vše vejde, název a cena vedle sebe jsou jeden řádek.
- iPhone 18 Pro: jedna fotka, víc fotek, dlouhá účtenka, dokončení, chyba, výpadek připojení, další pokus, nečitelná a prázdná účtenka, zrušení, světlý i tmavý režim, velké písmo, omezení pohybu.
