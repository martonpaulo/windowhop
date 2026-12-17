import WindowHopCapture
import WindowHopTestSupport

/// Isolated preferences with a preview cache of their own, so no test sees
/// another test's images.
@MainActor
final class IsolatedPreviews: IsolatedPreferences {
    lazy var previews = PreviewProvider(preferences: preferences)
}
