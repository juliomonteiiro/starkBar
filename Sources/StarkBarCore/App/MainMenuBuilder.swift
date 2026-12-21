import AppKit

enum MainMenuStrings {
    static let appName = "Stark Bar"
    static let about = "Sobre o Stark Bar"
    static let quit = "Encerrar Stark Bar"
    static let edit = "Editar"
    static let undo = "Desfazer"
    static let redo = "Refazer"
    static let cut = "Recortar"
    static let copy = "Copiar"
    static let paste = "Colar"
    static let selectAll = "Selecionar Tudo"
    static let window = "Janela"
    static let minimize = "Minimizar"
    static let close = "Fechar"
}

@MainActor
enum MainMenuBuilder {
    static func makeMainMenu() -> NSMenu {
        let menu = NSMenu(title: MainMenuStrings.appName)
        menu.addItem(submenuItem(makeAppMenu()))
        menu.addItem(submenuItem(makeEditMenu()))
        menu.addItem(submenuItem(makeWindowMenu()))
        return menu
    }

    static func install(on application: NSApplication) {
        let menu = makeMainMenu()
        application.mainMenu = menu
        application.windowsMenu = menu.items.last?.submenu
    }

    private static func makeAppMenu() -> NSMenu {
        let menu = NSMenu(title: MainMenuStrings.appName)
        menu.addItem(item(MainMenuStrings.about, #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""))
        menu.addItem(.separator())
        menu.addItem(item(MainMenuStrings.quit, #selector(NSApplication.terminate(_:)), "q"))
        return menu
    }

    private static func makeEditMenu() -> NSMenu {
        let menu = NSMenu(title: MainMenuStrings.edit)
        menu.addItem(item(MainMenuStrings.undo, Selector(("undo:")), "z"))
        menu.addItem(item(MainMenuStrings.redo, Selector(("redo:")), "z", modifiers: [.command, .shift]))
        menu.addItem(.separator())
        menu.addItem(item(MainMenuStrings.cut, #selector(NSText.cut(_:)), "x"))
        menu.addItem(item(MainMenuStrings.copy, #selector(NSText.copy(_:)), "c"))
        menu.addItem(item(MainMenuStrings.paste, #selector(NSText.paste(_:)), "v"))
        menu.addItem(item(MainMenuStrings.selectAll, #selector(NSText.selectAll(_:)), "a"))
        return menu
    }

    private static func makeWindowMenu() -> NSMenu {
        let menu = NSMenu(title: MainMenuStrings.window)
        menu.addItem(item(MainMenuStrings.minimize, #selector(NSWindow.performMiniaturize(_:)), "m"))
        menu.addItem(item(MainMenuStrings.close, #selector(NSWindow.performClose(_:)), "w"))
        return menu
    }

    private static func submenuItem(_ submenu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }

    private static func item(
        _ title: String,
        _ action: Selector,
        _ key: String,
        modifiers: NSEvent.ModifierFlags = .command
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = key.isEmpty ? [] : modifiers
        return item
    }
}
