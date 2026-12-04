// LCARS-inspired primitives for CaptainsLog
// — asymmetric elbow frames, pill controls, color cells, horizontal bars
// Strictly an aesthetic influence; not a copy of any branded UI.

const LCARS = {
  // Warm saturated palette on near-black
  bg:       '#07070a',
  panel:    '#0b0b0f',
  ink:      '#f3e9d8',   // warm off-white
  dim:      '#8a8173',   // muted warm grey
  rail:     '#FF9933',   // primary orange
  wheat:    '#FFCC66',
  russet:   '#CC6666',
  plum:     '#9966CC',
  steel:    '#6688CC',
  dusty:    '#C8A97E',
  // Type
  display:  "'Antonio', 'Oswald', 'Barlow Condensed', sans-serif",
  body:     "'Inter', -apple-system, sans-serif",
  mono:     "'JetBrains Mono', 'SF Mono', 'Menlo', monospace",
};

// ── Pill — LCARS-style capsule button/label ────────────────────────────────
function Pill({ children, color = LCARS.rail, textColor = '#000', width, height = 26, style = {}, align = 'flex-end', pad = 14 }) {
  return (
    <div style={{
      height, minWidth: height, width,
      background: color, color: textColor,
      borderRadius: height / 2,
      display: 'flex', alignItems: 'center', justifyContent: align,
      paddingLeft: pad, paddingRight: pad,
      fontFamily: LCARS.display, fontWeight: 500,
      fontSize: Math.round(height * 0.5),
      letterSpacing: '0.06em',
      textTransform: 'uppercase',
      lineHeight: 1,
      whiteSpace: 'nowrap',
      ...style,
    }}>{children}</div>
  );
}

// ── Cell — rectangular color block used as a label strip ───────────────────
function Cell({ children, color = LCARS.wheat, textColor = '#000', width, height = 26, style = {}, align = 'flex-end', pad = 12 }) {
  return (
    <div style={{
      height, width, background: color, color: textColor,
      display: 'flex', alignItems: 'center', justifyContent: align,
      paddingLeft: pad, paddingRight: pad,
      fontFamily: LCARS.display, fontWeight: 500,
      fontSize: Math.round(height * 0.5),
      letterSpacing: '0.06em', textTransform: 'uppercase',
      lineHeight: 1, whiteSpace: 'nowrap',
      ...style,
    }}>{children}</div>
  );
}

// ── Elbow — the signature LCARS "L" corner piece ───────────────────────────
// direction: 'tl' | 'tr' | 'bl' | 'br'
// The elbow is a block with a rounded inner corner cut out.
function Elbow({ color = LCARS.rail, width = 160, height = 90, radius = 40, direction = 'tl', thickness = 28, style = {} }) {
  // We draw via two divs: a horizontal bar and a vertical bar that overlap,
  // then apply a single large border-radius on the outside corner.
  const isTop = direction.includes('t');
  const isLeft = direction.includes('l');
  const br = {
    tl: `${radius}px 0 0 0`,
    tr: `0 ${radius}px 0 0`,
    bl: `0 0 0 ${radius}px`,
    br: `0 0 ${radius}px 0`,
  }[direction];
  return (
    <div style={{ position: 'relative', width, height, ...style }}>
      {/* horizontal bar */}
      <div style={{
        position: 'absolute', left: 0, right: 0, height: thickness,
        top: isTop ? 0 : 'auto', bottom: isTop ? 'auto' : 0,
        background: color,
        borderRadius: br,
      }} />
      {/* vertical bar */}
      <div style={{
        position: 'absolute', top: 0, bottom: 0, width: thickness,
        left: isLeft ? 0 : 'auto', right: isLeft ? 'auto' : 0,
        background: color,
        borderRadius: br,
      }} />
    </div>
  );
}

// ── HBar — horizontal divider with a gap and terminating pill ──────────────
function HBar({ color = LCARS.rail, height = 8, style = {}, children }) {
  return (
    <div style={{
      height, background: color, borderRadius: height / 2,
      ...style,
    }}>{children}</div>
  );
}

// ── Row — common LCARS layout: colored cell label + content ────────────────
function LabelRow({ label, color = LCARS.wheat, textColor = '#000', children, cellWidth = 96, gap = 8, style = {} }) {
  return (
    <div style={{ display: 'flex', gap, alignItems: 'stretch', ...style }}>
      <Cell color={color} textColor={textColor} width={cellWidth} height={22} align="flex-end" pad={10}>{label}</Cell>
      <div style={{ flex: 1, color: LCARS.ink, fontFamily: LCARS.body, fontSize: 13, display: 'flex', alignItems: 'center' }}>
        {children}
      </div>
    </div>
  );
}

// ── Left rail — stack of pills/cells forming the sidebar column ────────────
function LeftRail({ width = 120, children, style = {} }) {
  return (
    <div style={{
      width, display: 'flex', flexDirection: 'column', gap: 4,
      ...style,
    }}>{children}</div>
  );
}

// ── WaveformBars — fake live audio waveform ────────────────────────────────
function WaveformBars({ count = 48, color = LCARS.rail, height = 32, active = true, seed = 1 }) {
  // Deterministic pseudo-random so layout is stable
  const bars = [];
  let s = seed;
  for (let i = 0; i < count; i++) {
    s = (s * 9301 + 49297) % 233280;
    const r = s / 233280;
    const centerDist = Math.abs(i - count / 2) / (count / 2);
    const env = 1 - centerDist * 0.6;
    const h = Math.max(2, Math.round((0.25 + r * 0.75) * height * env));
    bars.push(h);
  }
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 2, height }}>
      {bars.map((h, i) => (
        <div key={i} style={{
          width: 2, height: h, background: color,
          opacity: active ? (0.5 + (h / height) * 0.5) : 0.25,
          borderRadius: 1,
        }} />
      ))}
    </div>
  );
}

// ── StageDots — 4 stage indicators for processing ──────────────────────────
// stages: ['transcribe', 'cleanup', 'categorize', 'name', 'enrich']
// state per stage: 'done' | 'active' | 'queued' | 'idle' | 'paused'
function StageDots({ stages, compact = false }) {
  const COLORS = {
    done:   LCARS.rail,
    active: LCARS.wheat,
    queued: LCARS.dusty,
    idle:   '#2a2520',
    paused: LCARS.russet,
  };
  const LABELS = ['TRN', 'CLN', 'CAT', 'NAM', 'ENR'];
  return (
    <div style={{ display: 'flex', gap: 4, alignItems: 'center' }}>
      {stages.map((st, i) => (
        <div key={i} style={{
          display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 3,
        }}>
          <div style={{
            width: compact ? 18 : 26, height: 4,
            background: COLORS[st],
            borderRadius: 2,
            opacity: st === 'idle' ? 0.6 : 1,
          }} />
          {!compact && (
            <div style={{
              fontFamily: LCARS.mono, fontSize: 8, letterSpacing: '0.12em',
              color: st === 'idle' ? LCARS.dim : LCARS.ink,
              opacity: st === 'idle' ? 0.5 : 0.9,
            }}>{LABELS[i]}</div>
          )}
        </div>
      ))}
    </div>
  );
}

// ── AppFrame — the actual macOS window wrapper, titleless, dark ────────────
function AppFrame({ width, height, children, style = {} }) {
  return (
    <div style={{
      width, height, background: LCARS.bg,
      borderRadius: 12,
      overflow: 'hidden',
      position: 'relative',
      boxShadow: '0 20px 60px rgba(0,0,0,0.6), 0 0 0 1px rgba(255,153,51,0.08)',
      fontFamily: LCARS.body,
      color: LCARS.ink,
      ...style,
    }}>
      {/* Titleless draggable strip with traffic lights only */}
      <div style={{
        position: 'absolute', top: 0, left: 0, right: 0, height: 28,
        display: 'flex', alignItems: 'center', gap: 8,
        paddingLeft: 14, zIndex: 10,
        pointerEvents: 'none',
      }}>
        <div style={{ width: 12, height: 12, borderRadius: 6, background: '#FF5F57' }} />
        <div style={{ width: 12, height: 12, borderRadius: 6, background: '#FEBC2E' }} />
        <div style={{ width: 12, height: 12, borderRadius: 6, background: '#28C840' }} />
      </div>
      {children}
    </div>
  );
}

Object.assign(window, {
  LCARS, Pill, Cell, Elbow, HBar, LabelRow, LeftRail,
  WaveformBars, StageDots, AppFrame,
});


// ════════════════════════════════════════════════════════════════════════════
// Shared pieces for the current feature set (Logs · Context · Settings)
// ════════════════════════════════════════════════════════════════════════════

// Category hues — each category the user defines gets its own rail colour.
function categoryColor(name, A) {
  const map = { PERSONAL: A.plum, PROFESSIONAL: A.steel, IDEAS: A.wheat, HEALTH: A.russet };
  return map[name] || LCARS.dusty;
}

// ── Btn — a real <button> drawn as an LCARS capsule ────────────────────────
function Btn({ children, color = LCARS.rail, textColor = '#000', height = 26, pad = 14, outline = false, title, disabled = false, style = {} }) {
  return (
    <button type="button" title={title} aria-label={title} disabled={disabled} style={{
      height, minWidth: height, padding: `0 ${pad}px`,
      background: outline ? 'transparent' : color,
      color: outline ? color : textColor,
      border: outline ? `1px solid ${color}` : 'none',
      borderRadius: height / 2,
      fontFamily: LCARS.display, fontWeight: 500,
      fontSize: Math.max(10, Math.round(height * 0.44)),
      letterSpacing: '0.1em', textTransform: 'uppercase',
      display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 6,
      whiteSpace: 'nowrap', cursor: disabled ? 'default' : 'pointer',
      opacity: disabled ? 0.45 : 1, flexShrink: 0,
      ...style,
    }}>{children}</button>
  );
}

// ── TextLink — quiet inline action (Details, Show all categories) ──────────
function TextLink({ children, color = LCARS.wheat, style = {} }) {
  return (
    <button type="button" style={{
      background: 'none', border: 'none', padding: 0, cursor: 'pointer',
      fontFamily: LCARS.display, fontSize: 11, letterSpacing: '0.12em',
      color, textTransform: 'uppercase', ...style,
    }}>{children}</button>
  );
}

// ── CategoryTag — small colour block naming a log's category ──────────────
function CategoryTag({ name, A, height = 14 }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 5, flexShrink: 0 }}>
      <div style={{ width: 4, height, background: categoryColor(name, A), borderRadius: 1 }} />
      <div style={{ fontFamily: LCARS.mono, fontSize: 10, letterSpacing: '0.08em', color: categoryColor(name, A) }}>{name}</div>
    </div>
  );
}

// ── Shell — titleless window, top elbow frame, LOGS / CONTEXT / SETTINGS rail
// Kept deliberately quiet: one title bar, one optional pill, three rail cells.
function Shell({ A, section = 'logs', title, pill, railExtra = null, height = 780, children }) {
  const nav = [['logs', 'LOGS'], ['context', 'CONTEXT'], ['settings', 'SETTINGS']];
  return (
    <AppFrame width={720} height={height}>
      <div style={{ display: 'flex', gap: 6, paddingTop: 34, paddingLeft: 10, paddingRight: 14, alignItems: 'flex-start' }}>
        <div style={{ width: 110 }}>
          <Elbow color={A.orange} width={110} height={56} radius={30} direction="tl" thickness={26} />
        </div>
        <div style={{ flex: 1, minWidth: 0, display: 'flex', alignItems: 'center', gap: 6 }}>
          <div style={{ flex: 1, height: 26, background: A.orange, borderRadius: '0 13px 13px 0',
            display: 'flex', alignItems: 'center', justifyContent: 'flex-end',
            paddingLeft: 18, paddingRight: 16, color: '#000',
            fontFamily: LCARS.display, fontWeight: 600, fontSize: 14, letterSpacing: '0.12em',
          }}>{title}</div>
          {pill && <Pill color={pill[1]} height={26} pad={12}>{pill[0]}</Pill>}
        </div>
      </div>

      <div style={{ display: 'flex', gap: 6, paddingLeft: 10, paddingRight: 14, marginTop: 6, height: height - 110 }}>
        <nav aria-label="Destinations" style={{ width: 110, display: 'flex', flexDirection: 'column', gap: 4, flexShrink: 0 }}>
          {nav.map(([id, label]) => (
            <a key={id} href={'#' + id} aria-current={id === section ? 'page' : undefined} style={{ textDecoration: 'none' }}>
              <Cell color={id === section ? A.orange : '#2a2520'} textColor={id === section ? '#000' : '#b8ad9b'}
                height={id === section ? 48 : 30} pad={10} align="flex-end">{label}</Cell>
            </a>
          ))}
          {railExtra && <div style={{ height: 20 }} />}
          {railExtra}
          <div style={{ flex: 1, minHeight: 8 }} />
          <Elbow color={A.orange} width={110} height={48} radius={36} direction="bl" thickness={26} />
        </nav>
        <div style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', overflow: 'hidden', position: 'relative', paddingLeft: 14, paddingTop: 4 }}>
          {children}
        </div>
      </div>
    </AppFrame>
  );
}

// ── SearchBar — smart search field + category filter ─────────────────────
function SearchBar({ A, query = '', filterLabel = 'ALL CATEGORIES', filterOpen = false }) {
  return (
    <div style={{ display: 'flex', gap: 6, alignItems: 'stretch' }}>
      <label style={{ flex: 1, display: 'flex', alignItems: 'stretch', minWidth: 0 }}>
        <Cell color={A.wheat} height={30} width={74} pad={10} style={{ borderRadius: '15px 0 0 15px' }}>SEARCH</Cell>
        <div style={{ flex: 1, minWidth: 0, background: '#0f0b08', border: `1px solid ${query ? A.orange : '#2a2520'}`, borderLeft: 'none',
          borderRadius: '0 15px 15px 0', display: 'flex', alignItems: 'center', padding: '0 12px', gap: 8 }}>
          <input readOnly value={query} placeholder="Search ideas, decisions, people, or projects"
            aria-label="Search logs by meaning"
            style={{ flex: 1, minWidth: 0, background: 'transparent', border: 'none', outline: 'none',
              fontFamily: LCARS.body, fontSize: 12.5, color: LCARS.ink }} />
          {query && <button type="button" aria-label="Clear search" style={{ background: 'none', border: 'none', color: LCARS.dim, fontFamily: LCARS.mono, fontSize: 12, cursor: 'pointer' }}>✕</button>}
        </div>
      </label>
      <Btn color={filterOpen ? A.orange : LCARS.dusty} height={30} pad={14} title="Filter logs by category">
        {filterLabel} ▾
      </Btn>
    </div>
  );
}

// ── StatusStrip — one status, at most one action ──────────────────────────
function StatusStrip({ A, tone = 'quiet', text, action, actionKind = 'primary' }) {
  const color = { quiet: LCARS.dim, active: A.wheat, failed: A.russet, recording: A.orange }[tone];
  return (
    <div role="status" style={{ display: 'flex', alignItems: 'center', gap: 10, height: 34, paddingRight: 0 }}>
      <div style={{ width: 7, height: 7, borderRadius: 4, background: color, flexShrink: 0 }} />
      <div style={{ flex: 1, minWidth: 0, fontFamily: LCARS.mono, fontSize: 11, letterSpacing: '0.06em', color: tone === 'quiet' ? '#b8ad9b' : color,
        whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{text}</div>
      {action && (actionKind === 'primary'
        ? <Btn color={tone === 'failed' ? A.orange : A.orange} height={26} pad={14}>{action}</Btn>
        : <Btn color={A.wheat} outline height={26} pad={14}>{action}</Btn>)}
    </div>
  );
}

// ── DateRule — date group header ──────────────────────────────────────────
function DateRule({ label, meta, color }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
      <div style={{ fontFamily: LCARS.display, fontSize: 13, letterSpacing: '0.2em', color }}>{label}</div>
      <div style={{ flex: 1, height: 1, background: '#2a2520' }} />
      {meta && <div style={{ fontFamily: LCARS.mono, fontSize: 10, color: LCARS.dim, letterSpacing: '0.15em' }}>{meta}</div>}
    </div>
  );
}

// ── Panel — section header cell + rule, used in Context and Settings ─────
function Panel({ label, color, width = 150, aside, children }) {
  return (
    <section>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 12 }}>
        <Cell color={color} height={20} width={width} pad={10}>{label}</Cell>
        <div style={{ flex: 1, height: 2, background: '#2a2520' }} />
        {aside}
      </div>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 8, paddingLeft: 4 }}>{children}</div>
    </section>
  );
}

function Helper({ children, style = {} }) {
  return <div style={{ fontFamily: LCARS.mono, fontSize: 10, color: LCARS.dim, letterSpacing: '0.05em', lineHeight: 1.5, ...style }}>{children}</div>;
}

// ── Checkbox / Switch (drawn, but real inputs underneath) ─────────────────
function Check({ on, color, label }) {
  return (
    <label style={{ display: 'flex', alignItems: 'center', gap: 10, cursor: 'pointer' }}>
      <input type="checkbox" readOnly checked={on} style={{ position: 'absolute', opacity: 0, width: 1, height: 1 }} />
      <span aria-hidden="true" style={{ width: 14, height: 14, borderRadius: 3, border: `2px solid ${on ? color : LCARS.dim}`,
        background: on ? color : 'transparent', display: 'flex', alignItems: 'center', justifyContent: 'center',
        fontSize: 10, color: '#000', fontWeight: 700 }}>{on ? '✓' : ''}</span>
      <span style={{ fontFamily: LCARS.body, fontSize: 12.5, color: LCARS.ink }}>{label}</span>
    </label>
  );
}

function Switch({ on, color, label, helper }) {
  return (
    <label style={{ display: 'flex', alignItems: 'center', gap: 12, background: '#0f0b08', padding: '10px 14px', cursor: 'pointer' }}>
      <span style={{ flex: 1 }}>
        <span style={{ display: 'block', fontFamily: LCARS.body, fontSize: 12.5, color: LCARS.ink }}>{label}</span>
        {helper && <span style={{ display: 'block', fontFamily: LCARS.mono, fontSize: 10, color: LCARS.dim, marginTop: 3 }}>{helper}</span>}
      </span>
      <input type="checkbox" role="switch" readOnly checked={on} style={{ position: 'absolute', opacity: 0, width: 1, height: 1 }} />
      <span aria-hidden="true" style={{ width: 44, height: 22, borderRadius: 11, background: on ? color : '#2a2520', position: 'relative', flexShrink: 0 }}>
        <span style={{ position: 'absolute', top: 2, left: on ? 24 : 2, width: 18, height: 18, borderRadius: 9, background: on ? '#000' : LCARS.dim }} />
      </span>
    </label>
  );
}

// ── Dialog — modal over a dimmed window ───────────────────────────────────
function Dialog({ A, label, color, title, children, actions, width = 440 }) {
  return (
    <div style={{ position: 'absolute', inset: 0, background: 'rgba(4,4,6,0.72)', zIndex: 20,
      display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
      <div role="dialog" aria-label={title} style={{ width, background: '#0b0b0f', borderRadius: 18,
        boxShadow: '0 24px 60px rgba(0,0,0,0.7)', border: '1px solid #2a2520', overflow: 'hidden' }}>
        <div style={{ display: 'flex', gap: 6, padding: '14px 14px 0' }}>
          <Cell color={color} height={22} width={120} pad={10} style={{ borderRadius: '11px 0 0 11px' }}>{label}</Cell>
          <div style={{ flex: 1, height: 22, background: '#1a1613', borderRadius: '0 11px 11px 0' }} />
        </div>
        <div style={{ padding: '16px 22px 4px' }}>
          <div style={{ fontFamily: LCARS.body, fontSize: 16, fontWeight: 600, color: LCARS.ink, lineHeight: 1.35 }}>{title}</div>
          <div style={{ marginTop: 10, fontFamily: LCARS.body, fontSize: 12.5, color: '#b8ad9b', lineHeight: 1.6 }}>{children}</div>
        </div>
        <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end', padding: '14px 18px 18px' }}>{actions}</div>
      </div>
    </div>
  );
}

Object.assign(window, {
  categoryColor, Btn, TextLink, CategoryTag, Shell, SearchBar, StatusStrip,
  DateRule, Panel, Helper, Check, Switch, Dialog,
});
