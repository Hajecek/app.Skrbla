# Welcome obrazovka: stroj času

**Proč:** přihlášení je teď nehybný formulář se vším najednou. První spuštění má pobavit a zůstat v hlavě, přihlášení je přitom pořád po ruce.

## Co chce uživatel
- Pořádně dobrou animovanou a interaktivní welcome (login) obrazovku.
- Dole přihlášení přes Apple nebo Google a pod tím možnost přihlásit se e-mailem.
- Celý zbytek obrazovky je animace: stroj času vyhodí maskota jako rytíře a druhého maskota z budoucnosti.
- Přetahují se. Rytíř nechápe moderní dobu a moderní maskot naopak.
- Už na úvodní obrazovce přijede díra, sežere maskota a na přihlášení ho vyprskne. Celé v animovanějším stylu.
- Nahoře nemá být nápis Skrbla.

## Přístupy
- **A. Stroj času, kostýmy kreslené v appce (vybráno):** tělo z obrázku `MascotBlank`, kostým a obličej z tvarů, jako u agenta v krytu soukromí. Ostré v každé velikosti, výrazy se dají měnit.
- **B. Živý 3D maskot z chatu dvakrát:** umí se otáčet, ale helma a hologram by se musely dopsat do jeho enginu a dvě stránky by startovaly pomalu.
- **C. Hotové video:** nejhezčí na první pohled, ale nedá se do něj sáhnout.
- Opuštěno: házení s jedním plyšákem, krmení mincemi, převlékárna.

## Příběh
1. Na úvodní obrazovce stojí maskot. Zprava k němu doskáče malá hladová díra, očichá ho a otevře se dokořán. Maskot se lekne, zapírá se, ale díra ho natáhne jako žvýkačku a spolkne. Pak krkne a skočí na kameru.
2. Letí se tunelem času, kolem prolétají letopočty. Maskot se v záblesku rozdvojí na rytíře a maskota z budoucnosti. Tunel se scvrkne zpátky na díru, za ní se objeví středověk vlevo a neonové město vpravo, kolem díry se srazí obě poloviny stroje času a zespodu vyjede přihlášení. Stroj se nafoukne a oba vyprskne.
3. Ze stroje vypadne mince. Oba po ní chňapnou a začnou se přetahovat: rytíř provazem, budoucnost světelným paprskem.
4. Hranice obou světů jde za mincí. Kdo zrovna vyhrává, toho svět zabírá větší část obrazovky.
5. Mezitím se dohadují v bublinách, jeden nerozumí penězům a věcem toho druhého.

## Hraní
- Tažením prstu po scéně jde přetahovanou ovlivnit, ťuknutím na maskota mu přidat sílu.
- Bez pomoci je to nerozhodně. S pomocí jeden vyhraje, poražený přeletí do cizí doby, pak se oba vrátí a začne nové kolo.
- Ťuknutí na stroj času ho rozjede naprázdno a vysype mince.
- Telefon cvaká podle síly zabrání, při výhře výrazněji. Bez zvuků.

## Přihlášení
- Panel dole: Apple, Google, pod nimi „Pokračovat e-mailem“ a drobně „Pokračovat bez účtu“. Po startu vyjede asi za tři sekundy, ťuknutí kamkoli úvod přeskočí. Pak už se na příběh nečeká.
- E-mail: panel se na místě promění ve formulář, šipka vrátí tlačítka. Vedou odtud „Vytvořit účet“ a „Zapomenuté heslo“ do dnešních oken.
- Při psaní hesla si rytíř sklopí hledí a budoucnost zatemní vizor. Když se heslo zobrazí, zase koukají.
- Při čekání se stroj roztočí, při chybě oba zavrtí hlavou, po přihlášení vyskočí a obrazovka se prolne dál.

## Rozhodnutí navržená mimo zadání
- Rytíř je zelený jako náš maskot, budoucnost je fialová, aby se nepletli.
- Bubliny tykají, jsou krátké a točí se kolem peněz a přihlášení.
- Úvod s dírou hraje jen po startu bez účtu. Po odhlášení se začíná až tunelem, přihlášeným zůstává start s poskočením a zámkem.
- Díra vypadá jako ostatní kresby: silný obrys, neonový okraj a rosolovité vlnění. Zůstane na přihlášení jako vír ve stroji.
- Při zadrhnutí se úvod zpomalí, nic nepřeskočí. Při prvním spuštění nové verze se scéna nejdřív nakreslí nanečisto za stojícím maskotem.
- S omezením pohybu je vidět rovnou hotová scéna, mění se jen bubliny.
- Pro VoiceOver je scéna skrytá, čte se název a tlačítka.
- V nízké ploše (klávesnice, na šířku) zmizí stroj a maskoti se zmenší. Obsah panelu má nejvýš 440 bodů.
- Scéna má v obou režimech stejné barvy, panel se řídí světlým a tmavým.

## Jak se to postaví
- `TugOfWar`: počítání přetahované bez kreslení, s testy.
- `HoleHunt`: pohyb díry, maskota a tunelu v úvodu, čistý výpočet z času.
- `WelcomeDirector`: v jaké části je příběh, kdo co říká, jak se kdo tváří.
- Kreslení: `KnightMascot`, `FutureMascot`, `TimeMachine` s vírem v Metalu, `HungryHole` a `TimeTunnel` (také Metal), pozadí `MedievalWorld` a `FutureWorld`.
- `WelcomeView` a `WelcomePanel` nahradí `LoginView`. `AuthState`, `AuthProviderButtons` a `RegisterView` se použijí, jak jsou.

## Mimo rozsah
Start přihlášeného, ověřování na serveru, vzhled registrace, obnova hesla.

## Ověření
- Testy přetahované: bez pomoci nikdo nevyhraje, s pomocí ano, dlouhý snímek ji nerozbije.
- Testy režie: první snímek sedí s úvodní obrazovkou, panel vyjede právě jednou, ťuknutí úvod přeskočí, po odhlášení se nehraje, omezený pohyb ukáže hotovou scénu, zásek nic nepřeskočí.
- iPhone 18 Pro: studený start, příběh, pomoc oběma stranám, výhra, e-mail s klávesnicí, špatné heslo, zrušené přihlášení, vstup bez účtu, odhlášení zpět, světlý i tmavý režim, velké písmo, omezení pohybu, na šířku.
