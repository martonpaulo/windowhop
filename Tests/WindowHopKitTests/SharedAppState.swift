import Testing

/// The suites that share process-wide state: `UserDefaults.standard`, the default
/// notification center and `ShortcutFormatter.keyLabels`. Nested here, they run one
/// test at a time, setup to teardown, as in `WindowHopCoreTests`.
@Suite(.serialized)
enum SharedAppState {}
