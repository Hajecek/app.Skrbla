# Potvrzení přihlášení z webu: dveře s vrátným

**Proč:** obrazovka „Jsi to ty?“ je teď jen panel se třemi čísly a tenkým proužkem, na kterém čas skoro není vidět. „To nejsem já“ vypadá jako obyčejné tlačítko a po ťuknutí se skoro nic nestane. A dokud člověk neodpoví, nedostane se ke zbytku aplikace.

## Co chce uživatel
- Lepší animace a design celého potvrzení.
- Lepší odpočet.
- Lepší design „To nejsem já“.
- Obrazovku jde shrnout dolů a ukáže se jako Tab Bar Accessory.

## Přístupy
- **A. Dveře s vrátným (zvoleno mnou, uživatel směr ještě nepotvrdil):** maskot v brýlích už vrátného hraje, i na webu. Dostane k tomu dveře a všechny stavy se odehrají na nich.
- **B. Jen vyladit dnešní obrazovku:** rychlejší, ale odpočet i zamítnutí by dál byly jen text v panelu.
- **C. Místo celé obrazovky rovnou jen lišta nad taby:** nejmíň ruší, jenže cizí přihlášení má být vidět hned.

## Jak to vypadá
- **Odpočet** svítí kolem dveří. Žárovky zhasínají zdola nahoru k ceduli, na které běží čas. Posledních 20 vteřin zčervenají.
- **Vrátný** vykoukne zpoza panelu, dýchá a občas si stáhne brýle, aby si člověka prohlédl.
- **Čísla** jsou klávesy, které se opravdu zmáčknou. Vybraná se roztáhne přes celou řadu a promění se v zámek.
- **To nejsem já:** za tlačítkem vykukuje zlodějíček a pod prstem se schová. Po ťuknutí vrátného ve dveřích vystřídá, spadne před něj mříž, žárovky blikají jako maják a panel zčervená. V něm je zápis, kdo a kdy to zkoušel, s razítkem Nepuštěno.
- **Schváleno:** dveře se rozsvítí, žárovkami proběhne vlna a maskot vyskočí.
- **Špatné číslo a vypršení** mají vlastní barvu panelu a zhasnuté dveře.

## Shrnutí do lišty
- Tahem dolů nebo šipkou vlevo nahoře. Obrazovka se pod prstem zmenšuje a dosedne do lišty nad taby.
- Tah smí začít kdekoli, i na čísle nebo na „To nejsem já“. Nikdy ale za člověka neodpoví, ani když prst skončí na klávese. Žádost shrnutá v liště odpověď odmítne i v modelu.
- V liště je vrátný s ubíhajícím kroužkem, zařízení a čas. Ťuknutí nebo tah nahoru obrazovku vrátí.
- Když čas vyprší v liště, lišta to řekne a po čtyřech vteřinách zmizí.

## Rozhodnutí navržená mimo zadání
- Shrnout jde jen nezodpovězená žádost. Vyřízenou tah dolů rovnou zavře.
- Když taby něco zakrývá (přidání, hledání, Skrbla AI, chat, otevřený panel), shrnout nejde. Lišta by nebyla vidět a žádost by se ztratila.
- Nová žádost se otevře přes celou obrazovku, i když předchozí čekala v liště. Stejně tak ťuknutí na oznámení.
- Kdo znal heslo, u toho obrazovka po zamítnutí poradí heslo změnit.
- iOS 26.0 neumí systémovou lištu schovat, proto tam je stejně vypadající vlastní. Od 26.1 je systémová.
- S omezením pohybu se všechno jen prolne a žárovky nebliknou.
- Server ani web se nemění.
