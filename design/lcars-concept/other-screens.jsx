// Context, Settings, Onboarding, menu bar panel, Recording menu and dialogs

// ── Context — everything that shapes the notes ──────────────────────────────
function ContextWindow({ accent }) {
  const A = accent;
  const corrections = [
    ['Rhabo', 'Pioneer Trust'],
    ['Anuk', 'Anouk'],
    ['Kwen', 'Qwen'],
  ];
  const cats = [
    ['PERSONAL', A.plum, false],
    ['PROFESSIONAL', A.steel, true],
    ['IDEAS', A.wheat, false],
  ];
  return (
    <Shell A={A} section="context" height={920} title="CAPTAINSLOG · CONTEXT"
      pill={['SAVED', A.wheat]}>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 32, paddingRight: 10 }}>
        <div>
          <div style={{ fontFamily: LCARS.display, fontSize: 28, letterSpacing: '0.04em', color: LCARS.ink, textTransform: 'uppercase', lineHeight: 1 }}>Context</div>
          <div style={{ fontFamily: LCARS.body, fontSize: 13, color: '#b0a796', marginTop: 6 }}>Shape the notes created from your recordings.</div>
        </div>

        <Panel label="WRITING CONTEXT" color={A.plum}>
          <label style={{ display: 'block' }}>
            <span style={{ position: 'absolute', width: 1, height: 1, overflow: 'hidden' }}>Personal context</span>
            <textarea readOnly rows={5} value={"I'm a Dutch software engineer working on voice tooling and local ML. I switch between Dutch and English mid-sentence. I often mention Anouk, my team at Pioneer Trust, and the projects CaptainsLog and Onboarding."}
              style={{ width: '100%', resize: 'none', background: '#0f0b08', border: `1px solid #2a2520`, borderLeft: `3px solid ${A.plum}`,
                padding: '12px 14px', fontFamily: LCARS.body, fontSize: 12.5, color: LCARS.ink, lineHeight: 1.55, outline: 'none' }} />
          </label>
          <Helper style={{ textAlign: 'right' }}>212 / 2000</Helper>
        </Panel>

        <Panel label="NAME & TERM CORRECTIONS" color={A.steel} width={190}>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 18px 1fr 26px', gap: 6, alignItems: 'center' }}>
            <Helper>HEARD AS</Helper><span /><Helper>WRITE AS</Helper><span />
            {corrections.map(([from, to]) => (
              <React.Fragment key={from}>
                <div style={{ background: '#0f0b08', padding: '7px 10px', fontFamily: LCARS.mono, fontSize: 11.5, color: '#d98f8f' }}>{from}</div>
                <div style={{ textAlign: 'center', fontFamily: LCARS.mono, color: LCARS.dim }}>→</div>
                <div style={{ background: '#0f0b08', padding: '7px 10px', fontFamily: LCARS.mono, fontSize: 11.5, color: A.orange }}>{to}</div>
                <button type="button" aria-label={'Remove correction for ' + from} style={{ height: 22, width: 22, borderRadius: 11, border: '1px solid #3a3128',
                  background: 'transparent', color: LCARS.dim, cursor: 'pointer', fontSize: 10 }}>✕</button>
              </React.Fragment>
            ))}
            <div style={{ border: '1px dashed #3a3128', padding: '7px 10px', fontFamily: LCARS.mono, fontSize: 11.5, color: LCARS.dim }}>Heard as…</div>
            <div style={{ textAlign: 'center', fontFamily: LCARS.mono, color: LCARS.dim }}>→</div>
            <div style={{ border: '1px dashed #3a3128', padding: '7px 10px', fontFamily: LCARS.mono, fontSize: 11.5, color: LCARS.dim }}>Write as…</div>
            <Btn color={A.steel} height={22} pad={0} title="Add correction" style={{ width: 22 }}>+</Btn>
          </div>
        </Panel>

        <Panel label="CATEGORIES" color={A.wheat}>
          <div style={{ display: 'flex', gap: 16 }}>
            <div style={{ width: 200, flexShrink: 0 }}>
              <div role="listbox" aria-label="Categories" style={{ background: '#0f0b08', border: '1px solid #2a2520' }}>
                {cats.map(([name, color, sel]) => (
                  <div key={name} role="option" aria-selected={sel} style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '10px 10px',
                    background: sel ? '#2a1d0e' : 'transparent', borderLeft: `3px solid ${sel ? A.orange : 'transparent'}` }}>
                    <span aria-hidden="true" style={{ fontFamily: LCARS.mono, fontSize: 11, color: LCARS.dim }}>⋮⋮</span>
                    <div style={{ width: 4, height: 14, background: color }} />
                    <span style={{ fontFamily: LCARS.mono, fontSize: 11, color: LCARS.ink, letterSpacing: '0.06em' }}>{name}</span>
                  </div>
                ))}
              </div>
              <div style={{ display: 'flex', gap: 2, marginTop: 4 }}>
                <Btn color={'#2a2520'} textColor={LCARS.ink} height={22} pad={0} title="Add category" style={{ width: 28, borderRadius: '11px 0 0 11px' }}>+</Btn>
                <Btn color={'#2a2520'} textColor={LCARS.ink} height={22} pad={0} title="Remove category" style={{ width: 28, borderRadius: '0 11px 11px 0' }}>−</Btn>
              </div>
            </div>
            <div style={{ flex: 1, display: 'flex', flexDirection: 'column', gap: 8 }}>
              <LabelRow label="NAME" color={A.steel} cellWidth={70}>
                <input readOnly value="professional" aria-label="Category name" style={{ flex: 1, background: '#0f0b08', border: `1px solid ${A.orange}`,
                  padding: '5px 8px', fontFamily: LCARS.mono, fontSize: 12, color: LCARS.ink, outline: 'none' }} />
              </LabelRow>
              <textarea readOnly rows={5} aria-label="Professional category description"
                value="Work at Pioneer Trust and side projects: meetings, decisions, architecture, people I work with, plans and follow-ups."
                style={{ resize: 'none', background: '#0f0b08', border: '1px solid #2a2520', padding: '10px 12px',
                  fontFamily: LCARS.body, fontSize: 12, color: LCARS.ink, lineHeight: 1.5, outline: 'none' }} />
              <Helper style={{ textAlign: 'right' }}>118 / 300</Helper>
            </div>
          </div>
          <Helper style={{ color: A.wheat }}>RENAMING APPLIES TO NEW LOGS · FILED LOGS KEEP THEIR FOLDER</Helper>
        </Panel>

      </div>
    </Shell>
  );
}

// ── Settings — part 1: input, storage, models ───────────────────────────────
function SettingsWindow({ accent, part = 1 }) {
  const A = accent;
  return (
    <Shell A={A} section="settings" title="CAPTAINSLOG · SETTINGS"
      pill={['v0.10.3', LCARS.dusty]}>
      {part === 1 ? <SettingsPartOne A={A} /> : <SettingsPartTwo A={A} />}
    </Shell>
  );
}

function SettingsPartOne({ A }) {
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 30, paddingRight: 10 }}>
      <div>
        <div style={{ fontFamily: LCARS.display, fontSize: 28, letterSpacing: '0.04em', color: LCARS.ink, textTransform: 'uppercase', lineHeight: 1 }}>Settings</div>
        <div style={{ fontFamily: LCARS.body, fontSize: 13, color: '#b0a796', marginTop: 6 }}>Make CaptainsLog work your way.</div>
      </div>

      <Panel label="AUDIO INPUT" color={A.russet} aside={<Btn color={A.wheat} outline height={22} pad={10}>Refresh devices</Btn>}>
        <MicOption A={A} name="AirPods Pro" meta="BLUETOOTH · 24 KHZ" level={0.58} selected />
        <MicOption A={A} name="MacBook Air Microphone" meta="BUILT-IN · 48 KHZ" />
      </Panel>

      <Panel label="STORAGE" color={A.wheat}>
        <div style={{ background: '#0f0b08', padding: '10px 14px', display: 'flex', alignItems: 'center', gap: 10 }}>
          <div style={{ fontFamily: LCARS.mono, fontSize: 18, color: A.orange }} aria-hidden="true">▣</div>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontFamily: LCARS.mono, fontSize: 11.5, color: LCARS.ink, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>~/Documents/Notes/CaptainsLog</div>
          </div>
          <Btn color={A.orange} height={26} pad={12}>Choose folder</Btn>
          <Btn color={A.wheat} outline height={26} pad={12}>Reveal</Btn>
        </div>
      </Panel>

      <Panel label="MODELS" color={A.steel}>
        <ModelRow A={A} name="Voxtral Small" role="SPEECH TO TEXT" size="15.03 GB" state="inuse" />
        <ModelRow A={A} name="Voxtral Mini" role="SPEECH TO TEXT" size="6.03 GB" state="installed" />
        <ModelRow A={A} name="Qwen 3.5" role="TEXT PROCESSING" size="5.6 GB" state="ready" />
        <ModelRow A={A} name="E5" role="SMART SEARCH" size="ON FIRST USE" state="later" />
      </Panel>
    </div>
  );
}

function SettingsPartTwo({ A }) {
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 30, paddingRight: 10 }}>
      <Panel label="UPDATES" color={A.orange}>
        <div style={{ background: '#0f0b08', padding: '10px 14px', display: 'flex', alignItems: 'center', gap: 10, borderLeft: `3px solid ${A.orange}` }}>
          <div style={{ flex: 1 }}>
            <div style={{ fontFamily: LCARS.body, fontSize: 12.5, color: LCARS.ink }}>Version 0.11.0 is available.</div>
          </div>
          <Btn color={A.orange} height={26} pad={12}>Install update</Btn>
        </div>
        <Switch on color={A.orange} label="Automatic update checks" />
        <Switch on color={A.orange} label="Install when idle" />
      </Panel>

      <Panel label="PROCESSING OUTPUTS" color={A.wheat} width={170}>
        <div style={{ fontFamily: LCARS.body, fontSize: 12, color: '#b0a796', lineHeight: 1.55 }}>
          Redo later stages for every recording. Audio and earlier results are kept.
        </div>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
          <Helper>DELETE FROM</Helper>
          <div role="radiogroup" aria-label="Delete from" style={{ display: 'flex', gap: 2 }}>
            <Btn color={A.wheat} height={24} pad={12} style={{ borderRadius: '12px 0 0 12px' }}>Cleanup</Btn>
            <Btn color={'#2a2520'} textColor={LCARS.ink} height={24} pad={12} style={{ borderRadius: '0 12px 12px 0' }}>Metadata</Btn>
          </div>
          <div style={{ flex: 1 }} />
          <Btn color={A.russet} outline height={24} pad={12}>Delete outputs…</Btn>
        </div>
      </Panel>

      <Panel label="DIAGNOSTICS" color={A.plum}>
        <div style={{ fontFamily: LCARS.body, fontSize: 12, color: '#b0a796', lineHeight: 1.55 }}>
          For problem reports. Never contains recordings, notes or file names.
        </div>
        <div style={{ display: 'flex', gap: 6 }}>
          <Btn color={A.plum} height={24} pad={12}>Copy activity log</Btn>
          <div style={{ width: 1, background: '#2a2520', margin: '0 6px' }} />
          <Btn color={A.russet} outline height={24} pad={12}>Clear activity log…</Btn>
        </div>
      </Panel>

      <Panel label="ABOUT" color={LCARS.dusty}>
        <div style={{ background: '#0f0b08', padding: '10px 14px', display: 'flex', alignItems: 'center', gap: 10 }}>
          <div style={{ flex: 1 }}>
            <div style={{ fontFamily: LCARS.body, fontSize: 12.5, color: LCARS.ink }}>CaptainsLog 0.10.3</div>
          </div>
          <Btn color={LCARS.dusty} outline height={24} pad={12}>Third-party notices</Btn>
        </div>
      </Panel>
    </div>
  );
}

function MicOption({ A, name, meta, level = 0, selected = false }) {
  return (
    <label style={{ display: 'flex', alignItems: 'center', gap: 10, background: selected ? '#1a1208' : '#0f0b08', padding: '10px 14px',
      borderLeft: `3px solid ${selected ? A.orange : 'transparent'}`, cursor: 'pointer' }}>
      <input type="radio" name="mic" readOnly checked={selected} style={{ position: 'absolute', opacity: 0, width: 1, height: 1 }} />
      <span aria-hidden="true" style={{ width: 12, height: 12, borderRadius: 6, border: `2px solid ${selected ? A.orange : LCARS.dim}`, background: selected ? A.orange : 'transparent' }} />
      <span style={{ flex: 1 }}>
        <span style={{ display: 'block', fontFamily: LCARS.body, fontSize: 12.5, color: LCARS.ink, fontWeight: 500 }}>{name}</span>
        <span style={{ display: 'block', fontFamily: LCARS.mono, fontSize: 9.5, color: LCARS.dim, marginTop: 2 }}>{meta}</span>
      </span>
      {level > 0 && <span aria-hidden="true" style={{ width: 120 }}><WaveformBars count={30} color={A.orange} height={18} active /></span>}
    </label>
  );
}

function ModelRow({ A, name, role, size, state }) {
  const status = {
    inuse: <Cell color={A.orange} height={18} width={74} pad={8}>IN USE</Cell>,
    installed: <><Btn color={A.wheat} outline height={22} pad={10}>Use</Btn><Btn color={A.russet} outline height={22} pad={10}>Delete</Btn></>,
    ready: <Cell color={'#2a2520'} textColor={LCARS.ink} height={18} width={74} pad={8}>READY</Cell>,
    later: <Cell color={'#2a2520'} textColor={LCARS.dim} height={18} width={74} pad={8}>LATER</Cell>,
  }[state];
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 10, background: '#0f0b08', padding: '10px 14px' }}>
      <div style={{ width: 6, height: 6, borderRadius: 3, background: state === 'inuse' || state === 'ready' ? A.orange : LCARS.dim }} />
      <div style={{ flex: 1 }}>
        <div style={{ fontFamily: LCARS.body, fontSize: 12.5, color: LCARS.ink }}>{name} <span style={{ fontFamily: LCARS.mono, fontSize: 9.5, color: LCARS.dim, marginLeft: 6 }}>{role}</span></div>
      </div>
      <div style={{ fontFamily: LCARS.mono, fontSize: 10, color: LCARS.dim }}>{size}</div>
      {status}
    </div>
  );
}

// ── Onboarding — storage, categories, models ────────────────────────────────
function OnboardingWindow({ accent }) {
  const A = accent;
  return (
    <AppFrame width={720} height={780}>
      <div style={{ display: 'flex', gap: 6, paddingTop: 38, paddingLeft: 10, paddingRight: 14, alignItems: 'flex-start' }}>
        <div style={{ width: 150 }}><Elbow color={A.orange} width={150} height={70} radius={40} direction="tl" thickness={34} /></div>
        <div style={{ flex: 1 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <div style={{ flex: 1, height: 34, background: A.orange, borderRadius: '0 17px 17px 0', display: 'flex', alignItems: 'center', justifyContent: 'flex-end',
              paddingRight: 20, color: '#000', fontFamily: LCARS.display, fontWeight: 600, fontSize: 18, letterSpacing: '0.14em' }}>WELCOME ABOARD</div>
            <Pill color={A.wheat} height={34} pad={14}>FIRST LAUNCH</Pill>
          </div>
        </div>
      </div>

      <div style={{ display: 'flex', gap: 6, paddingLeft: 10, paddingRight: 14, marginTop: 6, height: 626 }}>
        <div style={{ width: 150, display: 'flex', flexDirection: 'column', gap: 4 }}>
          <Cell color={A.orange} height={48} pad={10}>SETUP</Cell>
          <Cell color={'#2a2520'} textColor={'#b8ad9b'} height={30} pad={10}>ON THIS MAC</Cell>
          <div style={{ flex: 1 }} />
          <Elbow color={A.orange} width={150} height={60} radius={44} direction="bl" thickness={34} />
        </div>

        <div style={{ flex: 1, display: 'flex', flexDirection: 'column', gap: 28, paddingTop: 4, paddingLeft: 14, paddingRight: 10 }}>
          <div>
            <div style={{ fontFamily: LCARS.display, fontSize: 32, fontWeight: 500, letterSpacing: '0.04em', color: LCARS.ink, lineHeight: 1.05, textTransform: 'uppercase' }}>
              Your thoughts.<br /><span style={{ color: A.orange }}>Kept private.</span>
            </div>
            <div style={{ fontFamily: LCARS.body, fontSize: 13, color: '#b0a796', lineHeight: 1.6, marginTop: 10, maxWidth: 470 }}>
              Turn your recordings into clear, organized notes. Choose where to save your recordings and notes.
            </div>
          </div>

          <Panel label="1 · STORAGE LOCATION" color={A.russet} width={170}>
            <div style={{ background: '#0f0b08', padding: '10px 14px', display: 'flex', alignItems: 'center', gap: 10 }}>
              <div style={{ fontFamily: LCARS.mono, fontSize: 18, color: A.orange }} aria-hidden="true">▣</div>
              <div style={{ flex: 1, fontFamily: LCARS.mono, fontSize: 11.5, color: LCARS.ink }}>~/Documents/Notes/CaptainsLog</div>
              <Btn color={A.orange} height={26} pad={12}>Choose folder</Btn>
            </div>
          </Panel>

          <Panel label="2 · CATEGORIES" color={A.wheat} width={170}>
            <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
              <Check on color={A.orange} label="Personal" />
              <span style={{ width: 14 }} />
              <Check on color={A.orange} label="Professional" />
              <span style={{ width: 14 }} />
              <Btn color={A.wheat} outline height={22} pad={10}>+ Add category</Btn>
            </div>
          </Panel>

          <Panel label="MODELS" color={A.steel} width={170}>
            <ModelProgress A={A} name="Voxtral Small · speech" size="15 GB" pct={42} state="active" />
            <ModelProgress A={A} name="Qwen 3.5 · text" size="5.6 GB" pct={0} state="queued" />

          </Panel>

          <div style={{ flex: 1 }} />
          <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
            <Btn color={LCARS.dim} height={38} pad={20}>Quit</Btn>
            <div style={{ flex: 1 }} />
            <Btn color={A.orange} height={38} pad={22}>Set up CaptainsLog →</Btn>
          </div>
        </div>
      </div>
    </AppFrame>
  );
}

function ModelProgress({ A, name, size, pct, state }) {
  return (
    <div style={{ background: '#0f0b08', padding: '8px 14px', display: 'flex', alignItems: 'center', gap: 12 }}>
      <div style={{ width: 6, height: 6, borderRadius: 3, background: state === 'active' ? A.orange : LCARS.dim }} />
      <div style={{ width: 170, fontFamily: LCARS.mono, fontSize: 11, color: LCARS.ink }}>{name}</div>
      <div role="progressbar" aria-valuenow={pct} aria-valuemin={0} aria-valuemax={100} aria-label={name}
        style={{ flex: 1, height: 4, background: '#1a1613', borderRadius: 2, overflow: 'hidden' }}>
        <div style={{ width: `${pct}%`, height: '100%', background: A.orange }} />
      </div>
      <div style={{ fontFamily: LCARS.mono, fontSize: 10, color: LCARS.dim, width: 50, textAlign: 'right' }}>{size}</div>
      <div style={{ fontFamily: LCARS.display, fontSize: 10, letterSpacing: '0.12em', width: 56, textAlign: 'right',
        color: state === 'active' ? A.wheat : LCARS.dim }}>{state === 'active' ? `${pct}%` : state === 'later' ? 'ON USE' : 'QUEUED'}</div>
    </div>
  );
}

// ── Menu bar panel — record and status without the main window ─────────────
function MenuBarPanel({ accent }) {
  const A = accent;
  return (
    <div style={{ width: 340, height: 330, background: '#07070a', borderRadius: 14, border: '1px solid #2a2520', overflow: 'hidden',
      fontFamily: LCARS.body, color: LCARS.ink, padding: 12, display: 'flex', flexDirection: 'column', gap: 8 }}>
      <div style={{ display: 'flex', gap: 6, alignItems: 'center' }}>
        <Elbow color={A.orange} width={56} height={34} radius={18} direction="tl" thickness={20} />
        <div style={{ flex: 1, height: 20, background: A.orange, borderRadius: '0 10px 10px 0', alignSelf: 'flex-start', display: 'flex', alignItems: 'center',
          justifyContent: 'flex-end', paddingRight: 12, fontFamily: LCARS.display, fontSize: 12, letterSpacing: '0.14em', color: '#000' }}>CAPTAINSLOG</div>
      </div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 10, background: '#0f0b08', borderRadius: 20, padding: 8 }}>
        <button type="button" aria-label="Stop recording (⌘R)" style={{ width: 40, height: 40, borderRadius: 20, border: 'none', background: A.orange, display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
          <span style={{ width: 13, height: 13, background: '#000', borderRadius: 2 }} />
        </button>
        <button type="button" aria-label="Pause recording (⌘⇧P)" style={{ width: 32, height: 32, borderRadius: 16, border: 'none', background: A.wheat, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 3, cursor: 'pointer' }}>
          <span style={{ width: 3, height: 11, background: '#000' }} /><span style={{ width: 3, height: 11, background: '#000' }} />
        </button>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontFamily: LCARS.display, fontSize: 11, letterSpacing: '0.18em', color: A.wheat }}>RECORDING · 02:41</div>
          <div style={{ overflow: 'hidden' }}><WaveformBars count={34} color={A.orange} height={18} active /></div>
        </div>
      </div>
      <LabelRow label="INPUT" color={A.steel} cellWidth={72}><span style={{ fontSize: 12 }}>AirPods Pro</span></LabelRow>
      <LabelRow label="QUEUE" color={LCARS.dusty} cellWidth={72}><span style={{ fontSize: 12, color: '#b0a796' }}>2 logs waiting · starts after you stop</span></LabelRow>
      <div style={{ flex: 1 }} />
      <div style={{ height: 2, background: '#2a2520' }} />
      <button type="button" style={{ textAlign: 'left', background: 'none', border: 'none', padding: '4px 2px', color: LCARS.ink, fontFamily: LCARS.body, fontSize: 12.5, cursor: 'pointer', display: 'flex' }}>
        <span style={{ flex: 1 }}>Open CaptainsLog</span><span style={{ fontFamily: LCARS.mono, color: LCARS.dim, fontSize: 11 }}>⌘O</span>
      </button>
      <button type="button" style={{ textAlign: 'left', background: 'none', border: 'none', padding: '4px 2px', color: LCARS.ink, fontFamily: LCARS.body, fontSize: 12.5, cursor: 'pointer', display: 'flex' }}>
        <span style={{ flex: 1 }}>Quit</span><span style={{ fontFamily: LCARS.mono, color: LCARS.dim, fontSize: 11 }}>⌘Q</span>
      </button>
    </div>
  );
}

// ── Recording menu — native macOS menu, works on every screen ─────────────
function RecordingMenu() {
  const row = (label, key, opts = {}) => (
    <div style={{ display: 'flex', alignItems: 'center', height: 24, padding: '0 12px', margin: '0 5px', borderRadius: 5,
      background: opts.hi ? '#2f6fe0' : 'transparent', color: opts.off ? '#6e6e73' : '#f2f2f7', fontSize: 13 }}>
      <span style={{ flex: 1 }}>{label}</span><span style={{ color: opts.hi ? '#f2f2f7' : '#8e8e93' }}>{key}</span>
    </div>
  );
  return (
    <div style={{ width: 340, height: 210, background: '#1b1b1d', fontFamily: '-apple-system, "SF Pro Text", Inter, sans-serif' }}>
      <div style={{ height: 26, background: '#2a2a2d', display: 'flex', alignItems: 'center', gap: 18, padding: '0 14px', fontSize: 13, color: '#f2f2f7' }}>
        <span style={{ fontWeight: 700 }}>CaptainsLog</span><span>File</span><span>Edit</span>
        <span style={{ background: '#3a3a3e', padding: '1px 8px', borderRadius: 4 }}>Recording</span><span>Window</span>
      </div>
      <div role="menu" aria-label="Recording" style={{ marginLeft: 142, marginTop: 2, width: 186, background: '#2c2c2f', borderRadius: 8,
        border: '1px solid #3d3d41', padding: '5px 0', boxShadow: '0 12px 30px rgba(0,0,0,0.5)' }}>
        {row('Stop Recording', '⌘R', { hi: true })}
        {row('Pause Recording', '⇧⌘P')}
        <div style={{ height: 1, background: '#3d3d41', margin: '5px 10px' }} />
        {row('Minimize to Menu Bar', '⇧⌘M')}
        {row('Back to Logs', '⌘[', { off: true })}
      </div>
    </div>
  );
}

// ── Move to Trash confirmation ────────────────────────────────────────────
function TrashDialog({ accent }) {
  const A = accent;
  return (
    <div style={{ width: 500, height: 300, background: '#07070a', position: 'relative', borderRadius: 12, overflow: 'hidden' }}>
      <Dialog A={A} label="MOVE TO TRASH" color={A.russet} width={440}
        title="Move ‘Untitled recording from 3 December 17:21’ to the Trash?"
        actions={<>
          <Btn color={LCARS.dusty} height={30} pad={18}>Cancel</Btn>
          <Btn color={A.russet} height={30} pad={18}>Move to Trash</Btn>
        </>}>
        All files for this log, including its audio, will be moved to the Trash. You can recover them from there.
      </Dialog>
    </div>
  );
}

Object.assign(window, { ContextWindow, SettingsWindow, OnboardingWindow, MenuBarPanel, RecordingMenu, TrashDialog });
