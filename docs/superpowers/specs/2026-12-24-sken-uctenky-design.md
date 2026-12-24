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
- Hlášky se střídají po třech sekundách. Věta, že to může trvat půl minuty, zůstává.
- Když server odpoví, rozsvítí se všechny řádky, maskot se zaraduje, telefon cvakne a napíše se počet položek. Za necelou sekundu se ukážou položky.
- U nečitelné nebo prázdné účtenky se neslaví a jde se rovnou na položky.
- Při chybě se jde na začátek s hláškou jako dřív, křížek čtení zruší.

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
- `ReceiptScanView`: místo kolečka ukáže novou scénu, čtení na serveru se nemění a na hledání řádků nečeká.

## Mimo rozsah
Focení, výběr fotky, kontrola položek, server.

## Ověření
- Testy: paprsek začíná nahoře a nikdy neskočí, řádky se svítí až po přejetí, fotky se střídají, jedna fotka se neposouvá do strany, dlouhá účtenka zůstane čitelně široká, na nízké ploše se vše vejde, název a cena vedle sebe jsou jeden řádek.
- iPhone 18 Pro: jedna fotka, víc fotek, dlouhá účtenka, dokončení, chyba, zrušení, světlý i tmavý režim, velké písmo, omezení pohybu.
