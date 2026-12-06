import CoreGraphics
import Foundation
import Testing
@testable import IMacCam

struct NotchGeometryTests {
    // 14" MacBook Pro at the default "looks like" resolution.
    private let builtIn = NotchGeometry(
        screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        topInset: 32,
        leftAuxWidth: 650,
        rightAuxWidth: 650,
        menuBarHeight: 32
    )

    @Test func notchedScreenUsesTheCameraHousing() {
        #expect(builtIn.hasHardwareNotch)
        let slop = NotchGeometry.horizontalSlop
        #expect(builtIn.hitRect == CGRect(x: 650 - slop, y: 950, width: 212 + 2 * slop, height: 32))
    }

    @Test func clicksInsideTheNotchCount() {
        #expect(builtIn.contains(CGPoint(x: 756, y: 970)))
        #expect(builtIn.contains(CGPoint(x: 756, y: 982)), "cursor pinned to the top edge")
        #expect(builtIn.contains(CGPoint(x: 646, y: 960)), "within the side tolerance")
    }

    @Test func clicksOutsideTheNotchAreIgnored() {
        #expect(!builtIn.contains(CGPoint(x: 756, y: 940)), "below the menu bar")
        #expect(!builtIn.contains(CGPoint(x: 120, y: 970)), "on a menu on the left")
        #expect(!builtIn.contains(CGPoint(x: 1400, y: 970)), "on the status items")
    }

    @Test func screenWithoutNotchFallsBackToTopCenter() {
        let display = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
            topInset: 0,
            leftAuxWidth: nil,
            rightAuxWidth: nil,
            menuBarHeight: 25
        )
        #expect(!display.hasHardwareNotch)
        #expect(display.hitRect.midX == 960)
        #expect(display.hitRect.width == NotchGeometry.fallbackWidth)
        #expect(display.contains(CGPoint(x: 960, y: 1079)))
        #expect(!display.contains(CGPoint(x: 700, y: 1079)))
    }

    @Test func secondaryDisplayUsesItsOwnFrame() {
        let display = NotchGeometry(
            screenFrame: CGRect(x: 1512, y: 0, width: 2560, height: 1440),
            topInset: 0,
            leftAuxWidth: nil,
            rightAuxWidth: nil,
            menuBarHeight: 0
        )
        let expectedMidX: CGFloat = 1512 + 2560 / 2
        #expect(abs(display.hitRect.midX - expectedMidX) < 0.001)
        #expect(display.hitRect.height == NotchGeometry.fallbackHeight)
        #expect(display.contains(CGPoint(x: 2792, y: 1440)))
    }

    @Test func impossibleAuxiliaryAreasFallBack() {
        let odd = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1000, height: 800),
            topInset: 30,
            leftAuxWidth: 600,
            rightAuxWidth: 600,
            menuBarHeight: 30
        )
        #expect(!odd.hasHardwareNotch)
    }
}

struct MediaSaverTests {
    @Test func fileNamesAreTimestamped() throws {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 6
        components.hour = 14
        components.minute = 55
        components.second = 1
        let date = try #require(Calendar.current.date(from: components))

        #expect(MediaSaver.fileName(for: .photo, date: date) == "IMacCam-20261206-145501.jpg")
        #expect(MediaSaver.fileName(for: .video, date: date) == "IMacCam-20261206-145501.mov")
    }
}
