import Testing
@testable import Nogrammerly

/// #27: the field button and underlines stay off browser address bars and search fields.
@MainActor
@Suite struct FieldEligibilityTests {
    @Test func safariAddressBarIsSkipped() {
        // As Safari 26 reports it: AXTextField "Address and search bar" under the window's toolbar.
        let ancestors = ["AXGroup", "AXToolbar", "AXGroup", "AXGroup", "AXGroup", "AXGroup", "AXGroup", "AXWindow"]
        #expect(SystemWritingAssistant.isAddressOrSearchField(role: "AXTextField", subrole: nil, ancestorRoles: ancestors))
        #expect(SystemWritingAssistant.isAddressOrSearchField(role: "AXComboBox", subrole: nil, ancestorRoles: ancestors))
    }

    @Test func searchFieldsAreSkippedAnywhere() {
        #expect(SystemWritingAssistant.isAddressOrSearchField(role: "AXTextField", subrole: "AXSearchField", ancestorRoles: ["AXGroup", "AXWindow"]))
    }

    @Test func proseFieldsAreKept() {
        // A text area in a toolbar is still prose; an ordinary text field outside a toolbar is kept.
        #expect(!SystemWritingAssistant.isAddressOrSearchField(role: "AXTextArea", subrole: nil, ancestorRoles: ["AXToolbar", "AXWindow"]))
        #expect(!SystemWritingAssistant.isAddressOrSearchField(role: "AXTextField", subrole: nil, ancestorRoles: ["AXGroup", "AXSheet", "AXWindow"]))
        // A web page's input stops the ancestor walk at the web area, so the browser toolbar is never in its list.
        #expect(!SystemWritingAssistant.isAddressOrSearchField(role: "AXTextField", subrole: nil, ancestorRoles: ["AXGroup"]))
        #expect(!SystemWritingAssistant.isAddressOrSearchField(role: nil, subrole: nil, ancestorRoles: ["AXToolbar"]))
    }
}
