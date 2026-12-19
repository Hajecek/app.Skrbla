// Bot tak, jak běží v aplikaci. Stav mu posílá MascotView.swift přes setMascot.
import { useEffect, useState } from 'react';
import { createRoot } from 'react-dom/client';
import { BotAvatar } from './engine/BotAvatar';
import look from './bot.json';

function App() {
  const [live, setLive] = useState({});
  useEffect(() => {
    window.setMascot = (next) => setLive((old) => ({ ...old, ...next }));
  }, []);
  // Velikost musí sedět s MascotView.size.
  return <BotAvatar {...look} size={220} {...live} />;
}

createRoot(document.getElementById('root')).render(<App />);
