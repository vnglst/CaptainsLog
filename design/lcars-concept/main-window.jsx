// Logs — the main window. 720×780, titleless, dark.
// Current feature set: readable titles, categories, smart search + category
// filter, one-action status strip, per-row Resume/Retry, reprocess from a
// stage, log detail with folded Details, and a record dock that stays put.

const SAMPLE_LOGS = {
  queue: {
    t: '14:32', title: 'Rethinking the processing queue ordering', cat: 'PROFESSIONAL',
    summary: 'Stages run one after another today, but transcription could start on the next recording while cleanup runs on this one. Worth a sketch before touching the executor.',
    tags: ['architecture', 'pipeline'], state: 'processed',
  },
  walk: {
    t: '11:08', title: 'Morning walk — switching between Dutch and English', cat: 'PERSONAL',
    summary: 'Voxtral picks up the language by itself now. The spelling list does more for names than the personal context ever did, so keep both short.',
    tags: ['language', 'voxtral'], state: 'processed',
  },
  call: {
    t: '09:47', title: 'Call with Pioneer Trust about the onboarding rollout', cat: 'PROFESSIONAL',
    summary: 'Confirmed the Q2 launch. They want SSO before a wider rollout; I pushed back on scope. Share the phased plan by Friday.',
    tags: ['clients', 'roadmap', 'sso'], state: 'processed',
  },
  untitled: {
    t: '17:21', title: 'Untitled recording', cat: null, summary: '', tags: [],
    state: 'paused', note: 'Not processed yet',
  },
  failed: {
    t: '08:15', title: 'Untitled recording', cat: null, summary: '', tags: [],
    state: 'failed', note: 'Enrichment reached the output limit three times.',
  },
  waiting: {
    t: '13:02', title: 'Untitled recording', cat: null, summary: '', tags: [],
    state: 'waiting', note: 'Waiting for processing',
  },
  active: {
    t: '14:32', title: 'Rethinking the processing queue ordering', cat: null, summary: '', tags: [],
    state: 'active', stages: ['done', 'active', 'queued', 'queued', 'queued'], note: 'Cleaning up the transcript…',
  },
};

// ── MainWindow — variant picks the screen state ─────────────────────────────
// variant: ready | recording | paused | processing | search | actions | reprocess
function MainWindow({ accent, recordStyle = 'hero', variant = 'ready' }) {
  const A = accent;
  const L = SAMPLE_LOGS;
  const dockState = variant === 'recording' ? 'recording' : variant === 'paused' ? 'paused' : 'ready';

  const strip = {
    ready:      <StatusStrip A={A} tone="quiet" text="1 LOG WAITING" action="Process pending" />,
    actions:    <StatusStrip A={A} tone="quiet" text="1 LOG WAITING" action="Process pending" />,
    reprocess:  <StatusStrip A={A} tone="quiet" text="1 LOG WAITING" action="Process pending" />,
    recording:  <StatusStrip A={A} tone="recording" text="RECORDING · 02:41" />,
    paused:     <StatusStrip A={A} tone="quiet" text="RECORDING PAUSED · 02:41" />,
    processing: <StatusStrip A={A} tone="active" text="CLEANING UP · 1 OF 3" action="Pause processing" actionKind="secondary" />,
    search:     null,
  }[variant];

  return (
    <Shell A={A} section="logs" title="CAPTAINSLOG · LOGS"
      pill={variant === 'recording' ? ['● REC', A.russet] : ['LOCAL', A.wheat]}>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
        <SearchBar A={A} query={variant === 'search' ? 'transporter' : ''}
          filterLabel={variant === 'search' ? '2 CATEGORIES' : 'ALL CATEGORIES'} filterOpen={variant === 'search'} />
        {strip}
      </div>

      {variant === 'search' ? <SearchResults A={A} /> : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 4, marginTop: 18 }}>
          <DateRule label="TODAY" color={A.wheat} />
          {variant === 'processing' ? (
            <>
              <EntryRow A={A} e={L.active} />
              <EntryRow A={A} e={L.waiting} />
              <EntryRow A={A} e={L.failed} />
            </>
          ) : (
            <>
              <EntryRow A={A} e={L.queue} />
              <EntryRow A={A} e={L.walk} menuOpen={variant === 'actions'} />
              <div style={{ height: 12 }} />
              <DateRule label="YESTERDAY" color={LCARS.dusty} />
              <EntryRow A={A} e={L.untitled} />
            </>
          )}
        </div>
      )}

      {variant === 'search' && <CategoryPopover A={A} />}
      {variant === 'actions' && <ActionsMenu A={A} />}

      {variant === 'reprocess' && (
        <Dialog A={A} label="REPROCESS" color={A.wheat}
          title="Reprocess ‘Morning walk — switching between Dutch and English’ from cleanup?"
          actions={<>
            <Btn color={LCARS.dusty} height={30} pad={18}>Cancel</Btn>
            <Btn color={A.orange} height={30} pad={18}>Reprocess</Btn>
          </>}>
          Keeps the audio and transcript. The cleaned text, category, name and metadata are deleted now
          and come back when processing finishes.
        </Dialog>
      )}

      {variant === 'recording' && <MicMenu A={A} />}
      <RecordDock style={recordStyle} A={A} state={dockState} />
    </Shell>
  );
}

// ── EntryRow ────────────────────────────────────────────────────────────────
function EntryRow({ A, e, menuOpen = false }) {
  const status = {
    processed: <div role="img" aria-label="Processed" title="Processed" style={{ width: 7, height: 7, borderRadius: 4, background: A.orange, opacity: 0.8 }} />,
    active:  <Pill color={A.wheat} height={16} pad={8}>CLEANING UP</Pill>,
    waiting: <span style={{ fontFamily: LCARS.mono, fontSize: 9.5, letterSpacing: '0.1em', color: LCARS.dim }}>QUEUED</span>,
    paused:  <span style={{ fontFamily: LCARS.mono, fontSize: 9.5, letterSpacing: '0.1em', color: LCARS.dim }}>PAUSED</span>,
    failed:  <Pill color={A.russet} height={16} pad={8}>NEEDS ATTENTION</Pill>,
  }[e.state];

  return (
    <div style={{
      display: 'flex', gap: 14, alignItems: 'stretch', position: 'relative',
      padding: '14px 4px 16px', borderBottom: '1px solid #17130f',
      background: menuOpen ? 'rgba(255,153,0,0.05)' : 'transparent',
    }}>
      <div style={{ width: 40, paddingTop: 2, flexShrink: 0 }}>
        <div style={{ fontFamily: LCARS.mono, fontSize: 11, color: A.wheat }}>{e.t}</div>
      </div>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
          <div style={{ fontFamily: LCARS.body, fontSize: 14, fontWeight: 600, color: e.cat || e.state === 'processed' ? LCARS.ink : '#b8ad9b',
            flex: 1, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{e.title}</div>
          <div style={{ flexShrink: 0 }}>{status}</div>
        </div>

        {e.summary ? (
          <div style={{ fontFamily: LCARS.body, fontSize: 12, color: '#a9a090', lineHeight: 1.55, marginTop: 6,
            overflow: 'hidden', display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical' }}>{e.summary}</div>
        ) : (
          <div style={{ fontFamily: LCARS.mono, fontSize: 10.5, color: e.state === 'failed' ? '#d98f8f' : LCARS.dim, marginTop: 6 }}>{e.note}</div>
        )}

        <div style={{ display: 'flex', alignItems: 'center', gap: 12, minWidth: 0, marginTop: 10 }}>
          {e.state === 'active' && <StageDots stages={e.stages} compact />}
          {e.cat && <CategoryTag name={e.cat} A={A} />}
          {e.tags.slice(0, 2).map((t) => (
            <div key={t} style={{ fontFamily: LCARS.mono, fontSize: 9.5, color: LCARS.dim, whiteSpace: 'nowrap' }}>#{t}</div>
          ))}
          {e.state === 'paused' && <TextLink color={A.orange}>↻ Resume processing</TextLink>}
          {e.state === 'failed' && <>
            <TextLink color={A.orange}>↻ Retry processing</TextLink>
            <TextLink color={LCARS.dim}>Details</TextLink>
          </>}
          <div style={{ flex: 1 }} />
          <button type="button" aria-label={'Actions for ' + e.title} style={{
            height: 18, padding: '0 8px', borderRadius: 9, cursor: 'pointer', border: 'none',
            background: menuOpen ? A.orange : 'transparent',
            color: menuOpen ? '#000' : LCARS.dim, fontFamily: LCARS.mono, fontSize: 10, lineHeight: 1,
          }}>•••</button>
        </div>
      </div>
    </div>
  );
}

// ── ActionsMenu — row ••• menu with Reprocess submenu ───────────────────────
function ActionsMenu({ A }) {
  const item = (label, opts = {}) => (
    <button type="button" style={{
      display: 'flex', alignItems: 'center', gap: 8, width: '100%', height: 28, padding: '0 12px',
      background: opts.active ? '#2a1d0e' : 'transparent', border: 'none', cursor: 'pointer',
      borderLeft: `3px solid ${opts.active ? A.orange : 'transparent'}`,
      fontFamily: LCARS.body, fontSize: 12, color: opts.danger ? A.russet : LCARS.ink, textAlign: 'left',
    }}>
      <span style={{ flex: 1 }}>{label}</span>
      {opts.sub && <span style={{ fontFamily: LCARS.mono, fontSize: 10, color: A.orange }}>▸</span>}
    </button>
  );
  const box = { position: 'absolute', background: '#0f0b08', border: '1px solid #3a3128', borderRadius: 10,
    boxShadow: '0 16px 40px rgba(0,0,0,0.6)', padding: '6px 0', zIndex: 15 };
  return (
    <>
      <div role="menu" aria-label="Log actions" style={{ ...box, top: 262, right: 4, width: 200 }}>
        {item('Reveal in Finder')}
        {item('Reprocess', { sub: true, active: true })}
        <div style={{ height: 1, background: '#2a2520', margin: '5px 0' }} />
        {item('Move to Trash…', { danger: true })}
      </div>
      <div role="menu" aria-label="Reprocess from" style={{ ...box, top: 290, right: 208, width: 236 }}>
        <div style={{ padding: '4px 12px 6px', fontFamily: LCARS.display, fontSize: 10, letterSpacing: '0.16em', color: A.wheat }}>REPROCESS FROM</div>
        {item('Category, name and metadata')}
        {item('From cleanup (keep transcript)', { active: true })}
        {item('Everything (from audio)')}
      </div>
    </>
  );
}

// ── Search results + category filter popover ───────────────────────────────
function SearchResults({ A }) {
  const results = [
    { kind: 'KEYWORD MATCH', title: 'Debrief — the Darmok encounter', cat: 'PROFESSIONAL',
      excerpt: ['Two ', 'transporter', ' attempts were blocked by the El-Adrel scattering field, so the away team stayed on the surface overnight…'] },
    { kind: 'RELATED PASSAGE', title: 'Morning walk — switching between Dutch and English', cat: 'PERSONAL',
      excerpt: ['…names come out right once they are in the spelling list. ', 'Beaming them in by hand', ' each time is what I want to avoid.'] },
  ];
  return (
    <div style={{ marginTop: 22, display: 'flex', flexDirection: 'column', gap: 4 }}>
      <DateRule label="MOST RELEVANT FIRST" color={A.orange} />
      {results.map((r, i) => (
        <a key={i} href="#log-detail" style={{ textDecoration: 'none', display: 'flex', gap: 14, padding: '16px 4px 18px', borderBottom: '1px solid #17130f' }}>
          <div style={{ width: 40, fontFamily: LCARS.mono, fontSize: 11, color: i === 0 ? A.orange : LCARS.dim, paddingTop: 1 }}>{String(i + 1).padStart(2, '0')}</div>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ display: 'flex', gap: 10, alignItems: 'center' }}>
              <span style={{ fontFamily: LCARS.mono, fontSize: 9.5, letterSpacing: '0.12em', color: r.kind === 'KEYWORD MATCH' ? A.wheat : LCARS.dusty }}>{r.kind}</span>
              <CategoryTag name={r.cat} A={A} height={10} />
            </div>
            <div style={{ fontFamily: LCARS.body, fontSize: 14, fontWeight: 600, color: LCARS.ink, marginTop: 6 }}>{r.title}</div>
            <div style={{ fontFamily: LCARS.body, fontSize: 12, color: '#a9a090', lineHeight: 1.55, marginTop: 6 }}>
              {r.excerpt[0]}<mark style={{ background: 'rgba(232,155,60,0.22)', color: LCARS.ink, padding: '0 2px' }}>{r.excerpt[1]}</mark>{r.excerpt[2]}
            </div>
          </div>
          <div style={{ fontFamily: LCARS.mono, color: A.orange, fontSize: 12, alignSelf: 'center' }}>›</div>
        </a>
      ))}
    </div>
  );
}

function CategoryPopover({ A }) {
  return (
    <div role="dialog" aria-label="Filter by category" style={{
      position: 'absolute', top: 40, right: 0, width: 220, zIndex: 15,
      background: '#0f0b08', border: '1px solid #3a3128', borderRadius: 12,
      boxShadow: '0 16px 40px rgba(0,0,0,0.6)', padding: 12, display: 'flex', flexDirection: 'column', gap: 9,
    }}>
      <div style={{ fontFamily: LCARS.display, fontSize: 10, letterSpacing: '0.16em', color: A.wheat }}>SHOW CATEGORIES</div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}><div style={{ width: 4, height: 16, background: A.steel }} /><Check on color={A.orange} label="Professional" /></div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}><div style={{ width: 4, height: 16, background: A.plum }} /><Check on color={A.orange} label="Personal" /></div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}><div style={{ width: 4, height: 16, background: A.wheat }} /><Check on={false} color={A.orange} label="Ideas" /></div>
      <div style={{ height: 1, background: '#2a2520' }} />
      <TextLink color={A.orange} style={{ textAlign: 'left' }}>Show all categories</TextLink>
    </div>
  );
}

// ── MicMenu — input overlay above the dock; never pushes content ────────────
function MicMenu({ A }) {
  const devices = [
    ['MacBook Air Microphone', 'BUILT-IN', false],
    ['AirPods Pro', 'BLUETOOTH', true],
    ['Studio Display Microphone', 'USB', false],
  ];
  return (
    <div role="menu" aria-label="Microphone" style={{
      position: 'absolute', bottom: 104, right: 0, width: 268, zIndex: 15,
      background: '#0f0b08', border: '1px solid #3a3128', borderRadius: 12, padding: '8px 0',
      boxShadow: '0 16px 40px rgba(0,0,0,0.6)',
    }}>
      <div style={{ padding: '2px 12px 6px', fontFamily: LCARS.display, fontSize: 10, letterSpacing: '0.16em', color: A.wheat }}>INPUT</div>
      {devices.map(([name, meta, sel]) => (
        <button key={name} type="button" role="menuitemradio" aria-checked={sel} style={{
          display: 'flex', alignItems: 'center', gap: 10, width: '100%', padding: '7px 12px',
          background: sel ? '#2a1d0e' : 'transparent', border: 'none', borderLeft: `3px solid ${sel ? A.orange : 'transparent'}`,
          cursor: 'pointer', textAlign: 'left',
        }}>
          <span style={{ flex: 1 }}>
            <span style={{ display: 'block', fontFamily: LCARS.body, fontSize: 12, color: LCARS.ink }}>{name}</span>
            <span style={{ display: 'block', fontFamily: LCARS.mono, fontSize: 9, color: LCARS.dim, marginTop: 2 }}>{meta}</span>
          </span>
          {sel && <span style={{ color: A.orange, fontSize: 12 }}>✓</span>}
        </button>
      ))}
    </div>
  );
}

// ── RecordDock — same footprint in every state ──────────────────────────────
// state: ready | recording | paused | preparing.  Stop is never red.
function RecordDock({ style = 'hero', A, state = 'ready', mic = 'AirPods Pro' }) {
  const rec = state === 'recording', paused = state === 'paused', prep = state === 'preparing';
  const label = { ready: 'READY TO RECORD', recording: 'RECORDING · 02:41', paused: 'PAUSED · 02:41', preparing: 'PREPARING MODELS · 42%' }[state];
  const keys = { ready: '⌘R RECORD', recording: '⌘R STOP · ⌘⇧P PAUSE', paused: '⌘⇧P RESUME · ⌘R STOP', preparing: 'RECORDING AFTER SETUP' }[state];

  const glyph = (size) => rec
    ? <div style={{ width: size * 0.34, height: size * 0.34, borderRadius: 3, background: '#000' }} />
    : paused
      ? <div style={{ width: 0, height: 0, marginLeft: size * 0.06, borderTop: `${size * 0.17}px solid transparent`, borderBottom: `${size * 0.17}px solid transparent`, borderLeft: `${size * 0.26}px solid #000` }} />
      : <div style={{ width: size * 0.38, height: size * 0.38, borderRadius: '50%', background: prep ? '#3a3128' : '#000' }} />;
  const mainTitle = rec ? 'Stop recording (⌘R)' : paused ? 'Resume recording (⌘⇧P)' : 'Start recording (⌘R)';
  const Main = ({ size }) => (
    <button type="button" aria-label={mainTitle} title={mainTitle} disabled={prep} style={{
      width: size, height: size, borderRadius: size / 2, border: 'none', flexShrink: 0, cursor: 'pointer',
      background: prep ? '#2a2520' : A.orange, display: 'flex', alignItems: 'center', justifyContent: 'center',
    }}>{glyph(size)}</button>
  );
  const Second = ({ size }) => (rec || paused) ? (
    <button type="button" aria-label={rec ? 'Pause recording (⌘⇧P)' : 'Stop recording (⌘R)'} style={{
      width: size, height: size, borderRadius: size / 2, border: 'none', flexShrink: 0, cursor: 'pointer',
      background: rec ? A.wheat : '#2a2520', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 3,
    }}>
      {rec
        ? <><div style={{ width: 4, height: size * 0.36, background: '#000' }} /><div style={{ width: 4, height: size * 0.36, background: '#000' }} /></>
        : <div style={{ width: size * 0.32, height: size * 0.32, borderRadius: 2, background: LCARS.ink }} />}
    </button>
  ) : null;
  const wave = (count, h) => <WaveformBars count={count} color={rec ? A.orange : paused ? A.orange : '#3a3128'} height={h} active={rec} />;

  if (style === 'command') {
    return (
      <div style={{ position: 'absolute', bottom: 0, left: 0, right: 0, display: 'flex', gap: 6, alignItems: 'center', zIndex: 5 }}>
        <Btn color={prep ? '#2a2520' : A.orange} textColor={prep ? LCARS.dim : '#000'} height={40} pad={16} style={{ borderRadius: '20px 0 0 20px' }}>
          {rec ? '■ STOP' : paused ? '▶ RESUME' : '● RECORD'}
        </Btn>
        {(rec || paused) && <Btn color={rec ? A.wheat : '#2a2520'} textColor={rec ? '#000' : LCARS.ink} height={40} pad={12} style={{ borderRadius: 0 }}>{rec ? '▌▌ PAUSE' : '■ STOP'}</Btn>}
        <div style={{ flex: 1, height: 40, background: '#0f0b08', display: 'flex', alignItems: 'center', padding: '0 12px', gap: 10, minWidth: 0 }}>
          <div style={{ fontFamily: LCARS.mono, fontSize: 10, color: A.wheat, letterSpacing: '0.1em', whiteSpace: 'nowrap' }}>{label}</div>
          <div style={{ flex: 1, minWidth: 0, overflow: 'hidden' }}>{wave(40, 22)}</div>
        </div>
        <MicSelector A={A} name={mic} height={40} />
      </div>
    );
  }

  if (style === 'pill') {
    return (
      <div style={{ position: 'absolute', bottom: 0, left: 0, right: 0, height: 52, zIndex: 5,
        display: 'flex', gap: 8, alignItems: 'center', background: '#0f0b08', borderRadius: 26, padding: '0 12px 0 8px' }}>
        <Main size={38} />
        <Second size={30} />
        <div style={{ fontFamily: LCARS.mono, fontSize: 10, color: A.wheat, letterSpacing: '0.1em', whiteSpace: 'nowrap' }}>{label}</div>
        <div style={{ flex: 1, minWidth: 30, overflow: 'hidden' }}>{wave(30, 22)}</div>
        <MicSelector A={A} name={mic} height={28} />
      </div>
    );
  }

  // hero
  return (
    <div style={{ position: 'absolute', bottom: 0, left: 0, right: 0, zIndex: 5,
      background: '#0f0b08', borderRadius: 24, padding: 14, display: 'flex', alignItems: 'center', gap: 14,
      boxShadow: '0 -10px 30px rgba(7,7,10,0.9)' }}>
      <Main size={56} />
      <Second size={44} />
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontFamily: LCARS.display, fontSize: 11, letterSpacing: '0.2em', color: A.wheat, marginBottom: 4 }}>{label}</div>
        <div style={{ overflow: 'hidden' }}>{wave(rec || paused ? 44 : 52, 28)}</div>
      </div>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 6, alignItems: 'flex-end' }}>
        <MicSelector A={A} name={mic} height={28} />
        <div style={{ fontFamily: LCARS.mono, fontSize: 10, color: LCARS.dim, letterSpacing: '0.08em' }}>{keys}</div>
      </div>
    </div>
  );
}

// ── MicSelector — clickable device switcher in the dock ────────────────────
function MicSelector({ A, name = 'AirPods Pro', height = 28 }) {
  return (
    <button type="button" aria-label={'Microphone: ' + name} style={{
      display: 'flex', alignItems: 'stretch', gap: 2, height, flexShrink: 0, padding: 0,
      background: 'none', border: 'none', cursor: 'pointer',
    }}>
      <span style={{ background: A.orange, color: '#000', padding: '0 10px', display: 'flex', alignItems: 'center',
        borderRadius: `${height / 2}px 0 0 ${height / 2}px`, fontFamily: LCARS.display, fontSize: 11, letterSpacing: '0.1em' }}>INPUT</span>
      <span style={{ background: '#1a1208', padding: '0 12px', display: 'flex', alignItems: 'center', gap: 8,
        borderRadius: `0 ${height / 2}px ${height / 2}px 0`, border: `1px solid ${A.orange}`, borderLeft: 'none' }}>
        <span style={{ fontFamily: LCARS.body, fontSize: 11.5, fontWeight: 500, color: LCARS.ink }}>{name}</span>
        <span style={{ fontFamily: LCARS.mono, fontSize: 9, color: A.orange }}>▾</span>
      </span>
    </button>
  );
}

// ── LogDetail — reading a single log ────────────────────────────────────────
function LogDetail({ accent, recordStyle = 'hero' }) {
  const A = accent;
  return (
    <Shell A={A} section="logs" title="CAPTAINSLOG · LOG"
      pill={['LOCAL', A.wheat]}>
      {/* Pinned actions — stay in place while the text scrolls */}
      <div style={{ display: 'flex', gap: 6, alignItems: 'center', paddingBottom: 14, borderBottom: '1px solid #2a2520' }}>
        <Btn color={A.wheat} height={26} pad={12} title="Back to Logs (⌘[)">‹ LOGS</Btn>
        <div style={{ flex: 1 }} />
        <Btn color={A.wheat} outline height={26} pad={12} title="Copy the cleaned transcription">Copy text</Btn>
        <Btn color={A.wheat} outline height={26} pad={12}>Reveal in Finder</Btn>
      </div>

      <div style={{ overflow: 'hidden', flex: 1, paddingTop: 26, paddingRight: 24 }}>
        <div style={{ display: 'flex', gap: 10, alignItems: 'center' }}>
          <CategoryTag name="PROFESSIONAL" A={A} />
          <span style={{ fontFamily: LCARS.mono, fontSize: 10, color: LCARS.dim, letterSpacing: '0.08em' }}>FRIDAY 4 DEC 2026 · 09:47</span>
        </div>
        <h1 style={{ margin: '10px 0 0', fontFamily: LCARS.body, fontSize: 24, lineHeight: 1.25, fontWeight: 600, color: LCARS.ink }}>
          Call with Pioneer Trust about the onboarding rollout
        </h1>

        {/* Details fold — starts closed; opens to people, projects, companies, other names, tags */}
        <button type="button" aria-expanded="false" style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 14,
          padding: 0, background: 'none', border: 'none', cursor: 'pointer' }}>
          <span style={{ fontFamily: LCARS.mono, fontSize: 10, color: A.orange }}>▸</span>
          <span style={{ fontFamily: LCARS.display, fontSize: 11, letterSpacing: '0.16em', color: A.wheat }}>DETAILS</span>
          <span style={{ fontFamily: LCARS.mono, fontSize: 10, color: LCARS.dim }}>Elif, Johan · Onboarding · 3 tags</span>
        </button>

        {/* Saved audio playback */}
        <div style={{ marginTop: 22, display: 'flex', alignItems: 'center', gap: 12, background: '#0f0b08', padding: '8px 14px 8px 8px', borderRadius: 20 }}>
          <button type="button" aria-label="Play recording" style={{ width: 30, height: 30, borderRadius: 15, border: 'none', background: A.orange, cursor: 'pointer',
            display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
            <span style={{ width: 0, height: 0, marginLeft: 2, borderTop: '6px solid transparent', borderBottom: '6px solid transparent', borderLeft: '9px solid #000' }} />
          </button>
          <div style={{ flex: 1, position: 'relative', overflow: 'hidden' }}>
            <WaveformBars count={86} color={'#3a3128'} height={24} active={false} seed={7} />
            <div style={{ position: 'absolute', inset: 0, width: '32%', overflow: 'hidden' }}>
              <WaveformBars count={86} color={A.orange} height={24} active seed={7} />
            </div>
          </div>
          <span style={{ fontFamily: LCARS.mono, fontSize: 10.5, color: LCARS.ink }}>01:12 <span style={{ color: LCARS.dim }}>/ 03:47</span></span>
        </div>

        {/* Note */}
        <div style={{ marginTop: 28, fontFamily: LCARS.display, fontSize: 11, letterSpacing: '0.18em', color: A.wheat }}>SUMMARY</div>
        <p style={{ margin: '8px 0 0', fontFamily: LCARS.body, fontSize: 14, lineHeight: 1.6, color: LCARS.ink }}>
          Confirmed the Q2 launch. They want SSO before a wider rollout; I pushed back on scope. Share the phased plan by Friday.
        </p>
        <div style={{ marginTop: 26, fontFamily: LCARS.display, fontSize: 11, letterSpacing: '0.18em', color: A.wheat }}>TRANSCRIPT</div>
        <p style={{ margin: '8px 0 0', fontFamily: LCARS.body, fontSize: 14, lineHeight: 1.65, color: '#cfc5b3' }}>
          Just got off the call with Elif and Johan from Pioneer Trust. Good news first: the Q2 launch is confirmed.
          They want single sign-on in place before they roll it out more widely, which I understand, but I pushed back
          on doing everything at once. I suggested a phased plan instead, starting with the two pilot teams.
        </p>
      </div>
    </Shell>
  );
}

Object.assign(window, { MainWindow, EntryRow, RecordDock, MicSelector, LogDetail });
