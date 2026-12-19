// Zkušební stránka: posuvníky vpravo mění bota hned, Uložit je zapíše do bot.json.
import { useState } from 'react';
import { createRoot } from 'react-dom/client';
import { BotAvatar } from './engine/BotAvatar';
import { botAvatarPresets } from './engine/presets';
import { LIGHT_DEFAULTS } from './engine/draw';
import saved from './bot.json';

const SHAPES = {
  flower: 'Květina', clover: 'Čtyřlístek', star: 'Hvězda', circle: 'Kolečko', blob: 'Kapka barvy',
  ghost: 'Duch', cat: 'Kočka', cloud: 'Mrak', drop: 'Kapka', alien: 'Mimozemšťan', droid: 'Droid',
  mech: 'Robot', square: 'Čtverec', triangle: 'Trojúhelník', hexagon: 'Šestiúhelník', pill: 'Pilulka',
  pebble: 'Oblázek', puddle: 'Kaluž',
};
const MATERIALS = { fabric: 'Plyš', plastic: 'Plast', crisp: 'Ostrý', smooth: 'Hladký', flat: 'Plochý' };
const HATS = { none: 'Bez čepice', beret: 'Baret', beanie: 'Kulich', party: 'Party', crown: 'Koruna' };
const GLASSES = { none: 'Bez brýlí', round: 'Kulaté', square: 'Hranaté', shades: 'Sluneční' };
const FACES = { eyes: 'Jen oči', mouth: 'Oči a pusa' };
const STATES = { default: 'V klidu', working: 'Přemýšlí', sleeping: 'Spí' };

// [klíč, popisek, od, do, krok, výchozí]; výchozí může záviset na tvaru a materiálu
const shape = (key) => (look) => botAvatarPresets[look.type][key];
const light = (key) => (look) => LIGHT_DEFAULTS[look.shading === 'fabric' ? 'fabric' : 'other'][key];
const GROUPS = [
  ['Barva', [
    ['brightness', 'Světlost', 0.5, 1.5, 0.01, (look) => shape('brightness')(look) ?? 1],
    ['saturation', 'Sytost', 0.5, 2.5, 0.01, (look) => shape('saturation')(look) ?? 1.5],
  ]],
  ['Tělo', [
    ['depth', 'Tloušťka', 0.2, 2, 0.05, 0.65],
    ['roundness', 'Nafouknutí', 0, 1, 0.05, 1],
  ]],
  ['Obličej', [
    ['eyeSize', 'Velikost očí', 0.4, 2, 0.05, 1],
    ['eyeGap', 'Rozestup očí', 12, 40, 0.5, 25],
    ['faceScale', 'Velikost obličeje', 0.5, 1.5, 0.05, shape('faceScale')],
    ['faceX', 'Doleva a doprava', 35, 65, 0.5, shape('faceX')],
    ['faceY', 'Nahoru a dolů', 30, 75, 0.5, shape('faceY')],
  ]],
  ['Chlup', [
    ['furLength', 'Délka', 0.3, 2.5, 0.05, 1],
    ['furDensity', 'Hustota', 0.3, 2, 0.05, 1.6],
    ['furFuzz', 'Chmýří na okraji', 0, 1, 0.05, 0.9],
    ['furClumps', 'Chomáčky', 0, 1, 0.05, 0.4],
    ['furCurl', 'Kudrnatost', 0, 1, 0.05, 0.7],
    ['furGravity', 'Splývání dolů', 0, 1, 0.05, 0.9],
  ]],
  ['Světlo', [
    ['light', 'Směr', 0, 360, 5, light('light')],
    ['highlight', 'Světlá strana', 0, 2, 0.05, light('highlight')],
    ['shadow', 'Stín', 0, 2, 0.05, light('shadow')],
    ['rim', 'Zářící okraj', 0, 2, 0.05, light('rim')],
  ]],
  ['Pohyb', [
    ['speed', 'Rychlost', 0.3, 2, 0.05, 1],
    ['turn', 'Otáčení hlavy', 0, 2, 0.05, 1],
    ['jumpHeight', 'Výška skoku', 5, 45, 1, 26],
    ['jumpSpin', 'Otočky ve skoku', 0, 2, 1, 1],
    ['jumpEvery', 'Skok každých (s)', 0, 30, 1, 8],
  ]],
];

function Choice({ label, options, value, onChange }) {
  return (
    <label className="row">
      <span>{label}</span>
      <select value={value} onChange={(e) => onChange(e.target.value)}>
        {Object.entries(options).map(([key, name]) => <option key={key} value={key}>{name}</option>)}
      </select>
    </label>
  );
}

function Playground() {
  const [look, setLook] = useState(saved);
  const [stored, setStored] = useState(saved);
  const [state, setState] = useState('default');
  const [theme, setTheme] = useState('dark');
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false);

  const change = (patch) => {
    setNote('');
    setLook((old) => {
      const next = { ...old, ...patch };
      // Prázdná hodnota znamená výchozí, do souboru nepatří.
      for (const key of Object.keys(next)) if (next[key] === undefined || next[key] === '') delete next[key];
      return next;
    });
  };
  const isChanged = JSON.stringify(look) !== JSON.stringify(stored);

  const save = async () => {
    setBusy(true);
    try {
      const res = await fetch('/save', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(look) });
      if (!res.ok) throw new Error(await res.text());
      setStored(look);
      setNote('Uloženo. Teď stačí v Xcode znovu spustit aplikaci.');
    } catch (error) {
      setNote(`Neuložilo se: ${error.message}`);
    } finally {
      setBusy(false);
    }
  };

  return (
    <>
      <main className={`stage ${theme}`}>
        <div className="bar">
          {Object.entries(STATES).map(([key, name]) => (
            <button key={key} aria-pressed={state === key} onClick={() => setState(key)}>{name}</button>
          ))}
          <button onClick={() => setTheme(theme === 'dark' ? 'light' : 'dark')}>
            {theme === 'dark' ? 'Světlé pozadí' : 'Tmavé pozadí'}
          </button>
        </div>
        <BotAvatar {...look} state={state} theme={theme} size={300} />
        <div className="small">
          <BotAvatar {...look} state={state} theme={theme} size={44} interactive={false} />
          <div>V hlavičce</div>
        </div>
      </main>
      <aside>
        <h1>Skrbla bot</h1>
        <Choice label="Tvar" options={SHAPES} value={look.type} onChange={(type) => change({ type, path: undefined })} />
        <Choice label="Materiál" options={MATERIALS} value={look.shading} onChange={(shading) => change({ shading })} />
        <label className="row">
          <span>Barva</span>
          <input type="color" value={look.color ?? botAvatarPresets[look.type].color} onChange={(e) => change({ color: e.target.value })} />
        </label>
        <Choice label="Obličej" options={FACES} value={look.face ?? 'eyes'} onChange={(face) => change({ face })} />
        <Choice label="Čepice" options={HATS} value={look.hat ?? 'none'} onChange={(hat) => change({ hat: hat === 'none' ? undefined : hat })} />
        <Choice label="Brýle" options={GLASSES} value={look.glasses ?? 'none'} onChange={(glasses) => change({ glasses: glasses === 'none' ? undefined : glasses })} />
        <label className="row"><span>Sluchátka</span><input type="checkbox" checked={look.headphones ?? false} onChange={(e) => change({ headphones: e.target.checked || undefined })} /></label>
        <label className="row"><span>Motýlek</span><input type="checkbox" checked={look.bowTie ?? false} onChange={(e) => change({ bowTie: e.target.checked || undefined })} /></label>
        <label className="row"><span>Barva doplňků</span><input type="color" value={look.accessoryColor ?? '#27272b'} onChange={(e) => change({ accessoryColor: e.target.value })} /></label>

        {GROUPS.map(([title, rows]) => (
          <section key={title}>
            <h2>{title}</h2>
            {rows.map(([key, label, min, max, step, fallback]) => {
              const value = look[key] ?? (typeof fallback === 'function' ? fallback(look) : fallback);
              return (
                <label className="row" key={key}>
                  <span>{label}</span>
                  <output>{value}</output>
                  <input type="range" min={min} max={max} step={step} value={value} onChange={(e) => change({ [key]: Number(e.target.value) })} />
                </label>
              );
            })}
          </section>
        ))}

        <h2>Vlastní tvar</h2>
        <textarea aria-label="Vlastní tvar" spellCheck={false} placeholder="SVG cesta v rámečku 100 × 100, střed 50, 50" value={look.path ?? ''} onChange={(e) => change({ path: e.target.value })} />

        <div className="save">
          <button className="primary" disabled={busy || !isChanged} onClick={save}>{busy ? 'Ukládám…' : 'Uložit do aplikace'}</button>
          <button disabled={!isChanged} onClick={() => { setLook(stored); setNote(''); }}>Vrátit změny</button>
          <p className="note" role="status">{note || (isChanged ? 'Máš neuložené změny.' : 'Vše je uložené.')}</p>
        </div>
      </aside>
    </>
  );
}

createRoot(document.getElementById('root')).render(<Playground />);
