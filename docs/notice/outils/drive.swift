import ApplicationServices
// usage: drive <pid> press <texte> [prefix] | size <w> <h> | dump
let args = CommandLine.arguments
let pid = pid_t(args[1])!
let app = AXUIElementCreateApplication(pid)
func attr(_ e: AXUIElement, _ a: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, a as CFString, &v); return v }
func texts(_ e: AXUIElement) -> [String] { [kAXTitleAttribute, kAXValueAttribute, kAXDescriptionAttribute].compactMap { attr(e, $0) as? String } }
func find(_ e: AXUIElement, _ match: (String) -> Bool, _ d: Int = 0) -> AXUIElement? {
    if d > 40 { return nil }
    if texts(e).contains(where: match) { return e }
    for c in (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { if let f = find(c, match, d + 1) { return f } }
    return nil
}
switch args[2] {
case "press":
    let t = args[3], prefix = args.count > 4
    guard var el = find(app, { prefix ? $0.hasPrefix(t) : $0 == t }) else { print("introuvable: \(t)"); exit(1) }
    for _ in 0..<6 {
        var names: CFArray?; AXUIElementCopyActionNames(el, &names)
        if ((names as? [String]) ?? []).contains(kAXPressAction) { print("press", AXUIElementPerformAction(el, kAXPressAction as CFString).rawValue); exit(0) }
        if (attr(el, kAXRoleAttribute) as? String) == kAXRowRole { print("select", AXUIElementSetAttributeValue(el, kAXSelectedAttribute as CFString, kCFBooleanTrue).rawValue); exit(0) }
        guard let p = attr(el, kAXParentAttribute) else { break }
        el = p as! AXUIElement
    }
    print("pas d'action"); exit(1)
case "size":
    let wins = attr(app, kAXWindowsAttribute) as! [AXUIElement]
    var pt = CGPoint(x: 40, y: 60), sz = CGSize(width: Double(args[3])!, height: Double(args[4])!)
    AXUIElementSetAttributeValue(wins[0], kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &pt)!)
    print("size", AXUIElementSetAttributeValue(wins[0], kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &sz)!).rawValue)
case "button":
    let t = args[3]
    var found: [AXUIElement] = []
    func collect(_ e: AXUIElement, _ d: Int = 0) {
        if d > 40 { return }
        if (attr(e, kAXRoleAttribute) as? String) == kAXButtonRole, texts(e).contains(t) { found.append(e) }
        for c in (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { collect(c, d + 1) }
    }
    collect(app)
    // Le dernier trouvé : les boutons d'une fiche ouverte viennent après ceux de la fenêtre.
    guard let b = found.last else { print("bouton introuvable: \(t)"); exit(1) }
    print("button", AXUIElementPerformAction(b, kAXPressAction as CFString).rawValue)
case "menu":
    let t = args[3]
    guard var el = find(app, { $0.hasPrefix(t) }) else { print("introuvable: \(t)"); exit(1) }
    for _ in 0..<6 {
        var names: CFArray?; AXUIElementCopyActionNames(el, &names)
        if ((names as? [String]) ?? []).contains(kAXShowMenuAction) { print("menu", AXUIElementPerformAction(el, kAXShowMenuAction as CFString).rawValue); exit(0) }
        guard let p = attr(el, kAXParentAttribute) else { break }
        el = p as! AXUIElement
    }
    print("pas de menu"); exit(1)
case "scroll":
    let value = Double(args[3])! as CFNumber
    func scroll(_ e: AXUIElement, _ d: Int) {
        guard d < 30 else { return }
        if (attr(e, kAXRoleAttribute) as? String) == kAXScrollBarRole, (attr(e, kAXOrientationAttribute) as? String) == kAXVerticalOrientationValue {
            AXUIElementSetAttributeValue(e, kAXValueAttribute as CFString, value)
        }
        for c in (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { scroll(c, d + 1) }
    }
    scroll(app, 0); print("scroll")
default:
    func walk(_ e: AXUIElement, _ d: Int) {
        guard d < 16 else { return }
        let t = texts(e).filter { !$0.isEmpty }.joined(separator: "/")
        if !t.isEmpty { print(String(repeating: " ", count: d) + (attr(e, kAXRoleAttribute) as? String ?? "") + " " + t.prefix(70)) }
        for c in (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { walk(c, d + 1) }
    }
    walk(app, 0)
}
