import { readFileSync } from "node:fs";
import { join } from "node:path";
import { Seen } from "./seen";

// Part of the page itself, so that a logo can never be missing.
const picture = (logo: string) => `data:image/webp;base64,${readFileSync(join(process.cwd(), "logos", `${logo}.webp`), "base64")}`;

// The corridor: everything lines up with one slope for the ceiling side and one for the floor.
const top = (x: number) => 205 - 0.1 * x;
const floor = (x: number) => 500 + 0.215 * x;
const quad = (x0: number, x1: number, inset = 0) =>
  `M${x0 - inset} ${top(x0 - inset) - inset} L${x1 + inset} ${top(x1 + inset) - inset} L${x1 + inset} ${floor(x1 + inset)} L${x0 - inset} ${floor(x0 - inset)} Z`;

const DOORS = [
  { x0: 60, x1: 235, logo: "willow", name: "Willow" },
  { x0: 335, x1: 555, logo: "aqua", name: "Aqua Voice" },
  { x0: 665, x1: 945, logo: "superwhisper", name: "superwhisper" },
  { x0: 1265, x1: 1560, logo: "wispr-flow", name: "Wispr Flow", shut: true },
];
const OPENED = DOORS.filter((d) => !d.shut);

const COLOURS = <><stop stopColor="#3d8fff" /><stop offset=".5" stopColor="#9e6bff" /><stop offset="1" stopColor="#ff669e" /></>;

/** A splash on a logo that spans -50 to 50. It hits one corner and flies outwards, so the logo stays recognisable. Each door gets its own. */
function Splash({ seed }: { seed: number }) {
  let n = seed * 7919; const rnd = () => ((n = (n * 16807) % 2147483647) - 1) / 2147483646;
  const f = (v: number) => v.toFixed(1), long = (v: number) => v * (0.86 + rnd() * 0.28);
  const cx = 27, cy = -27, out = -Math.PI / 4, points = 260;
  const spikes = Array.from({ length: 17 }, (_, i) => {
    const a = (i / 17) * Math.PI * 2 + (rnd() - 0.5) * 0.3, reach = 0.35 + 0.65 * ((1 + Math.cos(a - out)) / 2);
    return { a, tall: (7 + rnd() ** 1.6 * 44) * reach, slim: 0.045 + rnd() * 0.05 };
  });
  const wob = [rnd() * 6, rnd() * 6, rnd() * 6];
  const edge = Array.from({ length: points }, (_, i) => {
    const a = (i / points) * Math.PI * 2;
    let d = 18 + 2.6 * Math.sin(2 * a + wob[0]) + 1.8 * Math.sin(3 * a + wob[1]) + 1.2 * Math.sin(5 * a + wob[2]);
    for (const q of spikes) {
      const o = Math.atan2(Math.sin(a - q.a), Math.cos(a - q.a));
      d += q.tall * (Math.exp(-((o / q.slim) ** 2)) + 0.16 * Math.exp(-((o / (q.slim * 3)) ** 2)));
    }
    return `${f(cx + Math.cos(a) * d)} ${f(cy + Math.sin(a) * d)}`;
  });
  return (
    <>
      <path d={`M${edge.join(" L")} Z`} />
      {/* Drops thrown off the longer streaks */}
      {spikes.filter((q) => q.tall > 9).map((q, i) => {
        const a = q.a + (rnd() - 0.5) * 0.06, d = 24 + q.tall * (1.25 + rnd() * 0.45), k = 1.6 + rnd() * 2, x = cx + Math.cos(a) * d, y = cy + Math.sin(a) * d;
        return <path key={i} fill={x > cx + 12 ? "#f468a6" : x < cx - 22 ? "#8f76ff" : "#bf6adb"} d={`M${f(-k * 2.6)} 0 C${f(-k)} ${f(-k * 0.5)} ${f(-k * 0.4)} ${f(-k)} ${f(k * 0.4)} ${f(-k)} A${f(k)} ${f(k)} 0 0 1 ${f(k * 0.4)} ${f(k)} C${f(-k * 0.4)} ${f(k)} ${f(-k)} ${f(k * 0.5)} ${f(-k * 2.6)} 0 Z`} transform={`translate(${f(x)} ${f(y)}) rotate(${f((a * 180) / Math.PI)})`} />;
      })}
      {Array.from({ length: 30 }, (_, i) => {
        const a = out + (rnd() - 0.5) * 4.4, d = 34 + rnd() ** 0.8 * 50;
        return <circle key={i} cx={f(cx + Math.cos(a) * d)} cy={f(cy + Math.sin(a) * d)} r={f(0.5 + rnd() ** 3 * 2.2)} />;
      })}
      {/* Drips running down the door */}
      {[[-9, long(70), 1.7], [3, long(150), 2.4], [13, long(104), 1.9]].map(([dx, end, w], i) => {
        const x = cx + dx + (rnd() - 0.5) * 3, y = cy + 9;
        return <path key={i} d={`M${f(x - w * 2.2)} ${y} C${f(x - w)} ${y + 8} ${f(x - w)} ${y + 14} ${f(x - w)} ${f(end - w * 5)} C${f(x - w * 1.7)} ${f(end - w * 1.6)} ${f(x - w)} ${f(end)} ${f(x)} ${f(end)} C${f(x + w)} ${f(end)} ${f(x + w * 1.7)} ${f(end - w * 1.6)} ${f(x + w)} ${f(end - w * 5)} C${f(x + w)} ${y + 14} ${f(x + w)} ${y + 8} ${f(x + w * 2.2)} ${y} Z`} />;
      })}
    </>
  );
}

/** Spilled inside an opened doorway, up against the frame. */
function Inside({ x0, x1, logo }: (typeof DOORS)[number]) {
  const wide = x1 - x0, y = floor(x1), left = x1 - wide * 0.7, at = (u: number, v: number) => `${x1 - wide * u} ${y - wide * v}`;
  return <path d={`M${left} ${floor(left) + 3} L${x1} ${y + 3} L${at(0, 0.5)} C${at(0.035, 0.52)} ${at(0.05, 0.44)} ${at(0.045, 0.34)} C${at(0.05, 0.27)} ${at(0.09, 0.31)} ${at(0.095, 0.2)} C${at(0.12, 0.12)} ${at(0.2, 0.15)} ${at(0.3, 0.17)} Z`} fill={`url(#in-${logo})`} />;
}

function Door(door: (typeof DOORS)[number]) {
  const { x0, x1, logo, name, shut } = door;
  const wide = x1 - x0, edge = shut ? x1 : x0 + wide * 0.76, dip = shut ? 0 : wide * 0.11;
  const y0 = top(x0), y1 = top(edge) + dip, b0 = floor(x0), b1 = floor(edge) - dip;
  const w = edge - x0, size = w * 0.62, slope = (y0 + b0 - y1 - b1) / -2 / w, middle = (y0 + b0) / 2 + slope * w * 0.5;
  const at = (u: number, v: number) => `${x0 + w * u} ${(y0 + (y1 - y0) * u) * (1 - v) + (b0 + (b1 - b0) * u) * v}`;
  return (
    <g>
      <path d={quad(x0, x1, wide * 0.055)} fill="#6f6a96" stroke="#050509" strokeWidth="6" strokeLinejoin="round" />
      <path d={quad(x0, x1)} fill="#050509" />
      {!shut && <Inside {...door} />}
      <path d={`M${x0} ${y0} L${edge} ${y1} L${edge} ${b1} L${x0} ${b0} Z`} fill={shut ? "url(#lit)" : "url(#leaf)"} stroke="#050509" strokeWidth="6" strokeLinejoin="round" />
      <path d={`M${at(0.1, 0.06)} L${at(0.9, 0.06)} L${at(0.9, 0.94)} L${at(0.1, 0.94)} Z`} fill="none" stroke="#050509" strokeOpacity=".35" strokeWidth="4" strokeLinejoin="round" />
      <circle cx={x0 + w * 0.89} cy={y1 + (b1 - y1) * 0.69} r={wide * 0.036} fill="#d9d5ee" stroke="#050509" strokeWidth="4" />
      <g transform={`matrix(1 ${slope} 0 1 ${x0 + w * (shut ? 0.56 : 0.5)} ${middle - (b0 - y0) * (shut ? 0.29 : 0.1)})`}>
        <image href={picture(logo)} x={-size / 2} y={-size / 2} width={size} height={size} clipPath="inset(0 round 22%)" />
        {!shut && (
          <>
            <clipPath id={`on-${logo}`}><rect x={3 - w / 2} y={-w * 3} width={w - 6} height={w * 6} /></clipPath>
            <g clipPath={`url(#on-${logo})`}><g transform={`scale(${size / 100})`} fill="url(#splash)"><Splash seed={x0} /></g></g>
          </>
        )}
        <text y={size / 2 + w * 0.17} textAnchor="middle" fontSize={w * (logo === "superwhisper" ? 0.1 : 0.122)} fill="#fff" fontWeight="600">{name}</text>
      </g>
    </g>
  );
}

/** What pours out of an opened door, in the app's colours instead of blood. */
function Spill({ x0, x1 }: { x0: number; x1: number }) {
  const w = x1 - x0, x = x0 + w * 0.8, y = floor(x), s = w / 280;
  return (
    <g transform={`translate(${x} ${y}) scale(${s})`} fill="url(#spill)">
      <path d="M-128 -28 L56 12 C64 34 40 44 22 42 C30 62 -6 60 -22 66 C-14 86 -58 78 -76 92 C-74 112 -122 98 -140 116 C-150 136 -196 116 -214 134 C-236 150 -274 140 -262 120 C-286 112 -252 96 -232 98 C-238 78 -196 82 -182 74 C-192 54 -150 60 -138 48 C-150 28 -104 34 -98 20 C-120 6 -110 -8 -128 -28 Z" />
      <ellipse cx="-300" cy="150" rx="13" ry="6" /><ellipse cx="-196" cy="162" rx="9" ry="4.5" /><ellipse cx="-20" cy="100" rx="11" ry="5" /><ellipse cx="-88" cy="132" rx="7" ry="3.5" /><ellipse cx="-262" cy="84" rx="8" ry="4" />
    </g>
  );
}

export function Meme() {
  return (
    <section className="wrap meme" aria-labelledby="meme-title">
      <h2 id="meme-title">Subscriptions had a good run.</h2>
      <Seen className="scene">
        <svg viewBox="0 0 1600 900" preserveAspectRatio="xMaxYMid slice" role="img" aria-label="A cartoon. The grim reaper, whose face is Talkeo's sound wave, has already visited three doors: Willow, Aqua Voice and superwhisper. Neon colour is splashed across their logos and spills over the floor. Now it knocks on the next door: Wispr Flow.">
          <defs>
            <linearGradient id="neon">{COLOURS}</linearGradient>
            {/* No blue here: it would vanish on a blue logo. */}
            <linearGradient id="splash" gradientUnits="userSpaceOnUse" x1="-22" x2="50"><stop stopColor="#9e6bff" /><stop offset=".45" stopColor="#c56ad6" /><stop offset="1" stopColor="#ff669e" /></linearGradient>
            {/* The doorway and the floor share one sweep of colour, so no seam shows between them. */}
            <linearGradient id="spill" gradientUnits="userSpaceOnUse" x1="-308" x2="56">{COLOURS}</linearGradient>
            {OPENED.map(({ x0, x1, logo }) => <linearGradient key={logo} id={`in-${logo}`} gradientUnits="userSpaceOnUse" x1={x0 - (x1 - x0) * 0.3} x2={x1}>{COLOURS}</linearGradient>)}
            <linearGradient id="face" gradientUnits="userSpaceOnUse" x1="-44" x2="44">{COLOURS}</linearGradient>
            <linearGradient id="wall" x2="1" y2=".3"><stop stopColor="#1b1930" /><stop offset="1" stopColor="#35305a" /></linearGradient>
            <linearGradient id="ground" x2="0" y2="1"><stop stopColor="#25223c" /><stop offset="1" stopColor="#12111c" /></linearGradient>
            <linearGradient id="leaf" x2="1"><stop stopColor="#4c4675" /><stop offset="1" stopColor="#3a355c" /></linearGradient>
            <linearGradient id="lit" x2="1"><stop stopColor="#8178bd" /><stop offset="1" stopColor="#6a62a3" /></linearGradient>
            <linearGradient id="robe" x2="1" y2=".4"><stop stopColor="#0a0a12" /><stop offset="1" stopColor="#1d1b2b" /></linearGradient>
            <filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="16" /></filter>
          </defs>
          <rect width="1600" height="900" fill="url(#wall)" />
          <path d={`M0 ${floor(0)} L1600 ${floor(1600)} V900 H0 Z`} fill="url(#ground)" />
          <path d={`M0 ${floor(0)} L1600 ${floor(1600)}`} stroke="#050509" strokeWidth="7" />
          {DOORS.map((door) => <Door key={door.name} {...door} />)}
          <g>
            <g filter="url(#glow)" opacity=".75">{OPENED.map((d) => <Spill key={d.name} {...d} />)}</g>
            {OPENED.map((d) => <Spill key={d.name} {...d} />)}
          </g>

          {/* The reaper */}
          <g strokeLinejoin="round" strokeLinecap="round">
            <g filter="url(#glow)" opacity=".5"><path d="M1090 232 C1010 232 985 300 992 372 C950 420 930 500 940 590 C950 690 960 740 930 790 L1190 800 C1210 700 1190 560 1175 470 L1160 330 Z" fill="url(#neon)" /></g>
            <path d="M1088 226 C1008 222 980 296 990 372 C946 408 924 492 934 586 C942 672 958 726 930 774 C904 816 850 806 812 830 C792 844 760 836 742 850 C800 868 846 852 884 862 C960 884 1052 886 1116 872 C1186 862 1214 812 1206 742 C1200 664 1176 600 1178 520 C1180 452 1168 402 1150 368 C1172 300 1152 230 1088 226 Z" fill="url(#robe)" stroke="#050509" strokeWidth="7" />
            <path d="M988 372 C1024 408 1108 412 1152 368 M1010 640 C1022 720 1016 790 990 850 M1112 620 C1130 710 1128 790 1108 862 M960 560 C976 620 976 690 966 740" fill="none" stroke="#8d86c4" strokeOpacity=".4" strokeWidth="5" />
            <path d="M1088 226 C1008 222 980 296 990 372 C946 408 924 492 934 586" fill="none" stroke="#9e6bff" strokeWidth="4" />
            {/* Inside the hood: the app's icon */}
            <path d="M1100 254 C1044 254 1022 304 1032 350 C1042 384 1130 386 1144 350 C1156 304 1144 254 1100 254 Z" fill="#030306" stroke="#050509" strokeWidth="5" />
            <g transform="translate(1089 316)" className="face">
              {[30, 62, 92, 50, 26].map((h, i) => <rect key={i} x={(i - 2) * 19 - 6} y={-h / 2} width="12" height={h} rx="6" fill="url(#face)" />)}
            </g>
            <text x="1096" y="604" textAnchor="middle" fontSize="52" fontWeight="600" fill="#fff" letterSpacing="-2.4">Talkeo</text>
            {/* Scythe */}
            <path d="M930 96 L1034 812" stroke="#050509" strokeWidth="24" /><path d="M930 96 L1034 812" stroke="#77709f" strokeWidth="12" />
            <path d="M950 150 C846 116 742 128 634 236 C672 106 802 26 940 82 Z" fill="#e9e6f7" stroke="#050509" strokeWidth="7" />
            <path d="M634 236 C742 128 846 116 950 150" fill="none" stroke="url(#neon)" strokeWidth="11" />
            <path d="M944 420 C916 452 906 512 924 566 C958 588 1006 570 1030 534 L1016 470 Z" fill="url(#robe)" stroke="#050509" strokeWidth="7" />
            <g fill="#f3f1fa" stroke="#050509" strokeWidth="5">{[0, 1, 2, 3].map((i) => <rect key={i} x={966 + i * 3} y={462 + i * 19} width="50" height="20" rx="10" />)}</g>
            {/* The knocking arm */}
            <g className="knock">
              <path d="M1146 384 C1186 408 1228 414 1276 402 L1290 452 C1290 512 1282 566 1262 612 C1244 548 1204 520 1160 528 Z" fill="url(#robe)" stroke="#050509" strokeWidth="7" />
              <path d="M1276 402 L1290 452 C1290 512 1282 566 1262 612" fill="none" stroke="#ff669e" strokeWidth="4" />
              <g fill="#f3f1fa" stroke="#050509" strokeWidth="5">
                <rect x="1272" y="412" width="42" height="24" rx="10" />
                {[0, 1, 2, 3].map((i) => <rect key={i} x={1306 - i * 2} y={388 + i * 18} width="38" height="20" rx="10" />)}
                <rect x="1296" y="396" width="20" height="42" rx="10" />
              </g>
            </g>
            <g className="lines" stroke="#fff" strokeWidth="7"><path d="M1366 424 L1390 424 M1360 456 L1380 472 M1340 482 L1348 504" /></g>
          </g>
        </svg>
      </Seen>
    </section>
  );
}
