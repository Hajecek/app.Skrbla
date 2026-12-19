# Skrbla bot

Náš vlastní maskot do chatu. Základ je květina z knihovny
[bot-avatars](https://libraries.dev/bots) (MIT, verze 0.2.2, commit `9194b0e`),
od které jsme se oddělili: kód je celý tady a můžeme v něm měnit cokoliv.

## Úpravy vzhledu

Poprvé je potřeba Node a jednou `npm install`. Pak v téhle složce:

    npm run dev

a otevřít http://localhost:4321. Změny jsou vidět hned. **Uložit do aplikace**
zapíše vzhled do `bot.json` a sestaví `Skrbla/Assistant/Mascot.html`.
Potom stačí v Xcode znovu spustit aplikaci.

Po ruční úpravě `bot.json` nebo kódu: `npm run build`.

## Co kde je

| Soubor | K čemu |
|---|---|
| `bot.json` | Vzhled bota. Co v něm chybí, má výchozí hodnotu. |
| `engine/draw.ts` | Kreslení těla, očí a pusy |
| `engine/engine.ts` | Pohyby: mrkání, rozhlížení, skok, přemýšlení, spánek |
| `engine/plastic.ts` | Materiály, hlavně plyš |
| `engine/wear.ts`, `engine/mesh.ts` | Čepice, brýle, sluchátka, motýlek |
| `engine/shapes.ts`, `engine/presets.ts` | Tvary těla, jejich barvy a místo pro obličej |
| `engine/types.ts` | Popis všech vlastností, které jdou dát do `bot.json` |
| `app.jsx` | Bot, jak běží v aplikaci |
| `playground.*`, `scripts/` | Zkušební stránka a sestavení |

Naše úpravy proti původní knihovně: `eyeSize`, `eyeGap`, `faceX`, `faceY`
a `faceScale`, plynulejší otočka, navazující skoky při rychlém ťukání, světlo bez
bliknutí z boku a zkouška otočky před prvním zobrazením. Soubor `engine/LICENSE` musí u kódu zůstat.
