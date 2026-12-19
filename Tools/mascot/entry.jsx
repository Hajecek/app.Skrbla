// Plyšová květina do chatu. Látku (`fabric`) umí jen webová verze knihovny
// bot-avatars, v BotAvatarsKit pro SwiftUI zatím není.
import { useEffect, useState } from 'react';
import { createRoot } from 'react-dom/client';
import { BotAvatar } from 'bot-avatars-src';

function Mascot() {
  const [props, setProps] = useState(window.mascotProps ?? {});
  useEffect(() => {
    window.setMascot = (next) => setProps((old) => ({ ...old, ...next }));
  }, []);
  return <BotAvatar type="flower" shading="fabric" size={220} {...props} />;
}

createRoot(document.getElementById('root')).render(<Mascot />);
