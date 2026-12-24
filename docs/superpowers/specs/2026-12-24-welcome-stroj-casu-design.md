# Welcome obrazovka: stroj času

**Proč:** přihlášení je teď nehybný formulář se vším najednou. První spuštění má pobavit a zůstat v hlavě, přihlášení je přitom pořád po ruce.

## Co chce uživatel
- Pořádně dobrou animovanou a interaktivní welcome (login) obrazovku.
- Dole přihlášení přes Apple nebo Google a pod tím možnost přihlásit se e-mailem.
- Celý zbytek obrazovky je animace: stroj času vyhodí maskota jako rytíře a druhého maskota z budoucnosti.
- Přetahují se. Rytíř nechápe moderní dobu a moderní maskot naopak.
- Už na úvodní obrazovce přijede díra, sežere maskota a na přihlášení ho vyprskne. Celé v animovanějším stylu.
- Nahoře nemá být nápis Skrbla.
- Tunelem se chvíli letí, pak oba vyprskne na přihlášení a odletí.
- Víc hlášek a opravdový souboj, nejen přetahování. Ve středověku lítají šípy, v budoucnosti zase jiné věci.

## Přístupy
- **A. Stroj času, kostýmy kreslené v appce (vybráno):** tělo z obrázku `MascotBlank`, kostým a obličej z tvarů, jako u agenta v krytu soukromí. Ostré v každé velikosti, výrazy se dají měnit.
- **B. Živý 3D maskot z chatu dvakrát:** umí se otáčet, ale helma a hologram by se musely dopsat do jeho enginu a dvě stránky by startovaly pomalu.
- **C. Hotové video:** nejhezčí na první pohled, ale nedá se do něj sáhnout.
- Opuštěno: házení s jedním plyšákem, krmení mincemi, převlékárna.

## Příběh
1. Na úvodní obrazovce stojí maskot. Zprava k němu doskáče malá hladová díra, očichá ho a otevře se dokořán. Maskot se lekne, zapírá se, ale díra ho natáhne jako žvýkačku a spolkne. Pak krkne a skočí na kameru.
2. Asi tři sekundy se letí tunelem času, kolem prolétají letopočty, hodiny, šípy, mince a rakety. V půlce se maskot v záblesku rozdvojí na rytíře a maskota z budoucnosti, křičí „Áááá!“ a „Jupííí!“ a zmizí v dálce.
3. Tunel se scvrkne zpátky na díru, za ní se objeví středověk vlevo a neonové město vpravo a zespodu vyjede přihlášení. Díra se zakucká, vyprskne rytíře, budoucnost a minci, krkne a odletí do nebe.
4. Oba se prohlédnou, pohádají o minci a začne souboj. Střídají se salvy, velké rány a šermování meče se světelným mečem. Rytíř se kryje štítem, budoucnost energetickou bublinou.
5. Co přeletí hranici, změní se ve věc z druhé doby: šíp v laser, hořící balvan v raketu. Lítají i daleko na nebi, když se zrovna nebojuje.
6. Bez pomoci je remíza. Oba se chytí mince a přetahují se: rytíř provazem, budoucnost světelným paprskem. Hranice světů jde za mincí. Po chvíli klidu se zase bojuje.
7. Mezitím se dohadují v bublinách, jeden nerozumí penězům a věcem toho druhého.

## Hraní
- Při souboji ťuknutí nebo švihnutí na jedné půlce vystřelí za toho, kdo na ní stojí. Kdo přijde o všechno zdraví, letí do cizí doby.
- Při přetahování jde táhnout prstem, ťuknutí na maskota mu přidá sílu.
- Pro poraženého se vrátí díra, spolkne ho a vyprskne zpátky doma.
- Ťuknutí na prázdné nebe vystřelí ohňostroj z mincí.
- Telefon cvaká podle síly zabrání, při výhře výrazněji. Bez zvuků.

## Přihlášení
- Panel dole: Apple, Google, pod nimi „Pokračovat e-mailem“ a drobně „Pokračovat bez účtu“. Po startu vyjede asi šest sekund po příjezdu díry, ťuknutí kamkoli úvod přeskočí. Pak už se na příběh nečeká.
- E-mail: panel se na místě promění ve formulář, šipka vrátí tlačítka. Vedou odtud „Vytvořit účet“ a „Zapomenuté heslo“ do dnešních oken.
- Při psaní hesla si rytíř sklopí hledí a budoucnost zatemní vizor. Když se heslo zobrazí, zase koukají.
- Při psaní se nebojuje, souboj se přeruší.
- Při čekání se vrátí díra a točí se, při chybě oba zavrtí hlavou, po přihlášení vyskočí a obrazovka se prolne dál.

## Rozhodnutí navržená mimo zadání
- Rytíř je zelený jako náš maskot, budoucnost je fialová, aby se nepletli.
- Bubliny tykají, jsou krátké a točí se kolem peněz a přihlášení.
- Úvod s dírou hraje jen po startu bez účtu. Po odhlášení se začíná až tunelem, přihlášeným zůstává start s poskočením a zámkem.
- Díra vypadá jako ostatní kresby: silný obrys, neonový okraj a rosolovité vlnění. Je to zároveň stroj času, kruhový stroj proto z obrazovky zmizel.
- Při zadrhnutí se úvod zpomalí, nic nepřeskočí. Při prvním spuštění nového sestavení se scéna nejdřív nakreslí nanečisto za stojícím maskotem. Souboj v tom není, stál by vteřinu navíc a plynulý je i bez toho.
- S omezením pohybu je vidět rovnou hotová scéna bez souboje, mění se jen bubliny.
- Pro VoiceOver je scéna skrytá, čte se název a tlačítka.
- V nízké ploše (klávesnice, na šířku) se jen přetahuje a maskoti se zmenší. Obsah panelu má nejvýš 440 bodů.
- Scéna má v obou režimech stejné barvy, panel se řídí světlým a tmavým.

## Jak se to postaví
- `TugOfWar`: počítání přetahované bez kreslení, s testy.
- `HoleHunt`: pohyb díry, maskota a tunelu v úvodu, čistý výpočet z času.
- `Duel`, `Shots`: pravidla souboje a let střel bez kreslení, s testy.
- `Dialogue`, `Sparks`: kdo zrovna mluví a létající částečky.
- `WelcomeDirector`: v jaké části je příběh a jak se kdo tváří, souboj je v `WelcomeDirector+Duel`. Každý snímek popíše jako `WelcomeFrame`.
- Kreslení: `Costumes`, `ShotLayer`, `DuelHUD`, `HungryHole` a `TimeTunnel` v Metalu, pozadí v `Worlds`.
- `WelcomeView` a `WelcomePanel` nahradí `LoginView`. `AuthState`, `AuthProviderButtons` a `RegisterView` se použijí, jak jsou.

## Mimo rozsah
Start přihlášeného, ověřování na serveru, vzhled registrace, obnova hesla.

## Ověření
- Testy přetahované: bez pomoci nikdo nevyhraje, s pomocí ano, dlouhý snímek ji nerozbije.
- Testy souboje: tahy se střídají spravedlivě, bez pomoci nikdo nepadne, vyřazení přijde jednou, střela změní dobu na hranici, bubliny jsou krátké.
- Testy režie: tunel trvá aspoň tři sekundy, díra odletí, souboj a přetahování se střídají, ťukáním jde vyhrát za oba, při hesle se nebojuje, při čekání se díra vrátí, první snímek sedí s úvodní obrazovkou, panel vyjede právě jednou, ťuknutí úvod přeskočí, po odhlášení se nehraje, omezený pohyb ukáže hotovou scénu, zásek nic nepřeskočí.
- iPhone 18 Pro: studený start, příběh, souboj bez pomoci i s ní, výhra, e-mail s klávesnicí, špatné heslo, zrušené přihlášení, vstup bez účtu, odhlášení zpět, světlý i tmavý režim, velké písmo, omezení pohybu, na šířku.
