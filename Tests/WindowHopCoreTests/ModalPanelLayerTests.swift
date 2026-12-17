import CoreGraphics
import Testing

@testable import WindowHopKit

/// The layer is a literal so the Kit builds on Linux; macOS's own value decides it.
struct ModalPanelLayerTests {
    @Test func theModalPanelLayerIsTheSystems() {
        #expect(PictureInPictureDetector.modalPanelLayer == Int(CGWindowLevelForKey(.modalPanelWindow)))
    }
}
