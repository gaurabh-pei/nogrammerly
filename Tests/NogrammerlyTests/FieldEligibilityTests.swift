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

    /// Walks a fake tree given as child → (parent, parent's role); a nil role is an unreadable ancestor.
    static func walk(from start: String, _ tree: [String: (parent: String, role: String?)]) -> [String] {
        SystemWritingAssistant.ancestorRoles(from: start, parent: { tree[$0]?.parent }, role: { node in
            tree.values.first { $0.parent == node }?.role
        })
    }

    @Test func walkReachesADeepToolbar() {
        // Twenty groups between the field and the toolbar: still found.
        var tree: [String: (parent: String, role: String?)] = [:]
        var child = "field"
        for level in 0..<20 { tree[child] = ("g\(level)", "AXGroup"); child = "g\(level)" }
        tree[child] = ("toolbar", "AXToolbar"); tree["toolbar"] = ("window", "AXWindow")
        let roles = Self.walk(from: "field", tree)
        #expect(roles.contains("AXToolbar") && roles.last == "AXWindow")
        #expect(SystemWritingAssistant.isAddressOrSearchField(role: "AXTextField", subrole: nil, ancestorRoles: roles))
    }

    @Test func walkStopsAtWebAreaAndUnreadableAncestors() {
        let web: [String: (parent: String, role: String?)] = [
            "input": ("form", "AXGroup"), "form": ("page", "AXWebArea"), "page": ("toolbar", "AXToolbar"), "toolbar": ("window", "AXWindow"),
        ]
        #expect(Self.walk(from: "input", web) == ["AXGroup"])
        let unknown: [String: (parent: String, role: String?)] = [
            "input": ("mystery", nil), "mystery": ("toolbar", "AXToolbar"), "toolbar": ("window", "AXWindow"),
        ]
        #expect(Self.walk(from: "input", unknown).isEmpty)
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
