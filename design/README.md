# Design references

The selected [Context and Settings redesign](CONTEXT-SETTINGS-REDESIGN.md)
records TASK-7's combined concept and the owner's chosen **Context** menu label.

The shipped interface is the Logs workspace implemented in [`FieldNotesContentView.swift`](../Sources/CaptainsLog/FieldNotesContentView.swift); `Sources/CaptainsLogApp` contains the launcher. It supports entry browsing, search and detail, recording, processing, onboarding, and Settings. See [`DESIGN-SYSTEM.md`](DESIGN-SYSTEM.md) for visual direction and reference images.

The images in `design/screens/` are conceptual design references. They are not captures of the current app and include illustrative values such as folder paths, entry counts, microphone names, and version numbers. Review or replace them before presenting them as product screenshots.

The [Settings redesign](SETTINGS-REDESIGN.md) records the ImageGen concept and
native toggle/checkbox implementation. Its image is also a concept reference,
not a product screenshot. Preview the Settings page with repository fixtures via
`make ui ARGS=eval-settings`.

The [LCARS concept](lcars-concept/CaptainsLog.html) is a Star Trek–style design canvas
for the current feature set. Open `CaptainsLog.html` in a browser; it is a concept, not the shipped design.
