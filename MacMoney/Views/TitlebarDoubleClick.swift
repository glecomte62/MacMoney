import AppKit
import SwiftUI

/// Action du double-clic sur la barre de titre, selon Réglages Système › Bureau et Dock
/// (« Double-cliquer sur la barre de titre d'une fenêtre pour… »).
enum TitlebarDoubleClickAction: Equatable {
    case zoom, minimize, none

    /// `actionSetting` : clé globale `AppleActionOnDoubleClick` (« Maximize », « Fill », « Minimize », « None ») ;
    /// `legacyMinimize` : ancienne clé `AppleMiniaturizeOnDoubleClick`. Sans réglage : agrandir (défaut du système).
    static func from(actionSetting: String?, legacyMinimize: Bool) -> TitlebarDoubleClickAction {
        switch actionSetting {
        case "Minimize": .minimize
        case "None": .none
        case .some: .zoom
        case nil: legacyMinimize ? .minimize : .zoom
        }
    }

    static var current: TitlebarDoubleClickAction {
        let defaults = UserDefaults.standard
        return from(actionSetting: defaults.string(forKey: "AppleActionOnDoubleClick"),
                    legacyMinimize: defaults.bool(forKey: "AppleMiniaturizeOnDoubleClick"))
    }
}

/// La barre d'outils peinte avec le dégradé du thème (zone brune du Livre coloré) ne transmet plus le double-clic
/// au système : la fenêtre ne s'agrandissait plus. On l'intercepte ici, hors des boutons, et on applique le réglage
/// du système. L'événement est consommé pour que l'action ne soit jamais faite deux fois.
struct TitlebarDoubleClick: NSViewRepresentable {
    final class Coordinator {
        var monitor: Any?
        weak var view: NSView?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let coordinator = context.coordinator
        coordinator.view = view
        coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak coordinator] event in
            guard event.clickCount == 2,
                  let window = coordinator?.view?.window, event.window === window,
                  Self.isInTitlebar(event.locationInWindow, of: window)
            else { return event }
            switch TitlebarDoubleClickAction.current {
            case .zoom: window.performZoom(nil)
            case .minimize: window.performMiniaturize(nil)
            case .none: break
            }
            return nil
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
        coordinator.monitor = nil
    }

    /// Dans la barre de titre / d'outils (au-dessus du contenu), et pas sur un bouton, un champ ou un élément d'outil.
    private static func isInTitlebar(_ point: NSPoint, of window: NSWindow) -> Bool {
        guard !window.styleMask.contains(.fullScreen), point.y > window.contentLayoutRect.maxY,
              let frameView = window.contentView?.superview
        else { return false }
        var hit = frameView.hitTest(frameView.convert(point, from: nil))
        while let view = hit {
            if view is NSControl || view is NSTextView { return false }
            let name = String(describing: type(of: view))
            if name.contains("ToolbarItemViewer") || name.contains("ToolbarButton") { return false }
            hit = view.superview
        }
        return true
    }
}
