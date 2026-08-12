import OSLog

/// One `Logger` per subsystem. Nothing sensitive — P12 passwords, private keys, full
/// entitlement dumps, API keys — is ever passed to any of these. See SECURITY.md.
public enum Log {
    private static let subsystem = "com.sideforge.app"

    public static let core = Logger(subsystem: subsystem, category: "Core")
    public static let vault = Logger(subsystem: subsystem, category: "Vault")
    public static let guardEngine = Logger(subsystem: subsystem, category: "Guard")
    public static let signing = Logger(subsystem: subsystem, category: "Signing")
    public static let install = Logger(subsystem: subsystem, category: "Install")
    public static let download = Logger(subsystem: subsystem, category: "Download")
    public static let catalog = Logger(subsystem: subsystem, category: "Catalog")
    public static let ui = Logger(subsystem: subsystem, category: "UI")
}
