import XCTest

/// Captures every main screen in one language for design review. Run by the
/// "iOS screenshots" workflow on a small iPhone, a large iPhone and an iPad.
final class ScreenshotTests: XCTestCase {
    private var app: XCUIApplication!
    private var language = "lt"

    override func setUpWithError() throws {
        continueAfterFailure = true
        language = ProcessInfo.processInfo.environment["SCREENSHOT_LANG"] ?? "lt"
        app = XCUIApplication()
        app.launchArguments = ["-uiScreenshots", "-lang", language]
        app.launch()
    }

    @MainActor
    func testCaptureScreens() throws {
        dismissInterruptions()
        snap("01-today")

        tap("tab.orders")
        snap("02-orders-list")
        if segment("orders.mode", index: 1) {
            snap("03-calendar-day")
            // The calendar's own view picker is the second segmented control.
            let calendarModes = app.segmentedControls.element(boundBy: 1)
            if calendarModes.waitForExistence(timeout: 3) {
                for (index, name) in ["04-calendar-week", "05-calendar-month", "06-calendar-agenda"].enumerated()
                where calendarModes.buttons.count > index + 1 {
                    calendarModes.buttons.element(boundBy: index + 1).tap()
                    snap(name)
                }
            }
            _ = segment("orders.mode", index: 0)
        }

        tap("tab.clients")
        snap("07-clients")
        // A client row (its label carries the phone number), not the header switcher.
        let firstClient = app.scrollViews.buttons.matching(NSPredicate(format: "label CONTAINS '+370'")).firstMatch
        if firstClient.waitForExistence(timeout: 2) {
            firstClient.tap()
            snap("08-client-profile")
            // Client value and care plan sit below the contacts.
            app.swipeUp()
            snap("08b-client-value")
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }

        tap("tab.team")
        snap("09-team")

        tap("tab.studio")
        snap("10-studio")
        // Studio → Zones and bays (Zona → Boksas).
        let zones = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'zon' OR label CONTAINS[c] 'зон'")).firstMatch
        if zones.waitForExistence(timeout: 3) {
            zones.tap()
            snap("10b-zones")
            // The system back button (the tab bar is hidden on inner screens).
            let back = app.navigationBars.buttons["BackButton"]
            if back.waitForExistence(timeout: 2) { back.tap() }
        }

        // Studio → Reports (owner pulse; pay needs a linked server).
        tap("tab.studio")
        let reports = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Ataskait' OR label BEGINSWITH[c] 'Report' OR label BEGINSWITH[c] 'Отчёт'")).firstMatch
        if reports.waitForExistence(timeout: 3) {
            reports.tap()
            snap("10c-reports")
            app.swipeUp()
            snap("10d-reports-more")
            let back = app.navigationBars.buttons["BackButton"]
            if back.waitForExistence(timeout: 2) { back.tap() }
        }

        tap("tab.today")
        let assistant = app.buttons["assistant.open"]
        if assistant.waitForExistence(timeout: 2) {
            assistant.tap()
            snap("11-senis")
        }
    }

    // MARK: - Helpers

    private func tap(_ identifier: String) {
        let button = app.buttons[identifier]
        if button.waitForExistence(timeout: 4) { button.tap() }
        dismissInterruptions()
    }

    private func segment(_ identifier: String, index: Int) -> Bool {
        let control = app.segmentedControls[identifier]
        guard control.waitForExistence(timeout: 3), control.buttons.count > index else { return false }
        control.buttons.element(boundBy: index).tap()
        return true
    }

    /// Consent and notification prompts would hide the screens.
    private func dismissInterruptions() {
        for label in ["Tęsti", "Continue", "Продолжить", "Allow", "Leisti", "Разрешить", "Sutinku", "I agree", "Согласен"] {
            let button = app.buttons[label]
            if button.exists && button.isHittable { button.tap() }
        }
    }

    private func snap(_ name: String) {
        sleep(1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "\(language)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
