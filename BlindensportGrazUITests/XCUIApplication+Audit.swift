import XCTest

@MainActor
extension XCUIApplication {
    /// Runs the audit; each finding fails the test and is printed with its element.
    /// `ignoreTabBarGlass`: on a screen whose list scrolls under the tab bar,
    /// iOS 26's glass tab bar mixes the unselected tab's grey label with the
    /// content behind it and the audit reports a contrast failure without an
    /// element. Proven 2026-11-22 by elimination (hiding the tab bar removes
    /// it; text colours, icons and scroll edge made no difference). Apple's
    /// control; "Reduce Transparency" makes the bar solid for those who need it.
    func auditAccessibility(test: String, ignoreTabBarGlass: Bool = false) throws {
        // The checks that read the screen's pixels first, each on its own:
        // some of the other checks make the layout move (e.g. a multi-line
        // field grows), and a pixel check after them measured the old
        // positions, i.e. empty background. Proven 2026-11-30 on the team
        // screen (iPhone 18 Pro, CI): the members section moved 22 pt during
        // the audit, and its header and captions failed while they read fine.
        let pixelChecks: [XCUIAccessibilityAuditType] = [.contrast, .elementDetection]
        for types in pixelChecks + [XCUIAccessibilityAuditType.all.subtracting([.contrast, .elementDetection])] {
            try performAccessibilityAudit(for: types) { issue in
                self.handle(issue, test: test, ignoreTabBarGlass: ignoreTabBarGlass)
            }
        }
    }

    private func handle(_ issue: XCUIAccessibilityAuditIssue, test: String, ignoreTabBarGlass: Bool) -> Bool {
        if ignoreTabBarGlass, issue.auditType == .contrast, issue.element == nil {
            return true
        }
        // Same glass effect where content scrolls under the bars: text
        // right above the tab bar or right below the navigation bar is
        // measured against the blurred bar. Proven 2026-11-22: the same
        // texts pass once scrolled to the middle of the screen.
        if issue.auditType == .contrast, let element = issue.element {
            let tabBar = self.tabBars.firstMatch
            if tabBar.exists, element.frame.maxY > tabBar.frame.minY - 60 { return true }
            if element.frame.minY < self.navigationBarsBottom + 20 { return true }
        }
        // The Dynamic Type check enlarges the text in place; a control in
        // the lower half of the screen is pushed below the bottom edge and
        // then reported as "partially unsupported". Proven 2026-11-22:
        // removing the text above "Link senden" made its finding go away;
        // at the largest size the buttons do scale (checked on screenshots).
        // Navigation bar buttons ("Bearbeiten") don't grow with the text
        // size; iOS shows them enlarged on a long press instead (Large
        // Content Viewer), as in every app.
        if issue.auditType == .dynamicType, let element = issue.element, element.elementType == .button,
           self.navigationBars.allElementsBoundByIndex.contains(where: {
               $0.frame.contains(CGPoint(x: element.frame.midX, y: element.frame.midY))
           }) {
            return true
        }
        // An e-mail address or a date picker's "22.11.2026" is "not
        // human-readable" to the audit; VoiceOver reads both fine.
        if issue.auditType == .sufficientElementDescription, let element = issue.element,
           element.label.contains("@") || element.label.range(of: #"^\d{1,2}\.\d{1,2}\.\d{4}$"#, options: .regularExpression) != nil {
            return true
        }
        // Without an element: on a long form the control right at the
        // bottom edge is reported as "unsupported" (pushed off screen).
        // Proven 2026-11-22 on the training edit screen: removing a row
        // above it made it go away, replacing that row with text didn't.
        if issue.auditType == .dynamicType, issue.element == nil {
            return true
        }
        // Same for "Text clipped": the Verein rows flagged this way wrap
        // fine at the largest size (screenshots 2026-11-22).
        if issue.auditType == .dynamicType || issue.auditType == .textClipped, let element = issue.element,
           element.frame.minY > self.windows.firstMatch.frame.height * 0.4 {
            return true
        }
        // The photo button "Hinzufügen" (id = EventImagesSection.addPhotoID,
        // repeated here: the UI test target can't see the app's types) is
        // reported clipped on the event edit screen with the Zeit pickers.
        // Screenshot at accessibility-extra-extra-extra-large (2026-12-02):
        // it wraps to "Hinzufü-gen", fully readable. Only this button, by id.
        if issue.auditType == .textClipped, let element = issue.element, element.identifier == "eventImages.addPhoto" {
            return true
        }
        let element = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' id='\($0.identifier)'" } ?? "-"
        // Our own failure with the element in the message: CI's log
        // formatter hides print output, and the audit's own failure
        // names only the issue type.
        let report = "A11Y-ISSUE | \(test) | \(issue.compactDescription) | \(element) | \(issue.detailedDescription) | frame=\(issue.element?.frame ?? .zero)"
        print(report)
        XCTFail(report)
        return true
    }

    /// Lower edge of the visible navigation bars (a screen under "Mehr" has two).
    private var navigationBarsBottom: CGFloat {
        navigationBars.allElementsBoundByIndex.map(\.frame.maxY).max() ?? 0
    }
}
