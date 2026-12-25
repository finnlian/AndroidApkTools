import Cocoa
import FlutterMacOS
import Security

class MainFlutterWindow: NSWindow {
  private let service = "local.codex.android-sign-tool"

  /// 初始化桌面窗口，仅将原生文件面板、偏好和钥匙串操作暴露给 Flutter。
  override func awakeFromNib() {
    let controller = FlutterViewController()
    contentViewController = controller
    minSize = NSSize(width: 880, height: 620)
    setContentSize(NSSize(width: 1080, height: 780))
    center()
    RegisterGeneratedPlugins(registry: controller)
    let channel = FlutterMethodChannel(
      name: "apk_tools/desktop", binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, reply in
      self?.handle(call, reply: reply)
    }
    super.awakeFromNib()
  }

  /// 处理桌面请求。call 含方法与参数，reply 返回结果或系统错误。
  private func handle(_ call: FlutterMethodCall, reply: @escaping FlutterResult) {
    let args = call.arguments as? [String: String] ?? [:]
    let path = args["path"] ?? ""
    let defaults = UserDefaults.standard
    switch call.method {
    case "open", "directory", "save":
      let panel: NSSavePanel
      if call.method == "save" {
        panel = NSSavePanel()
        panel.nameFieldStringValue = args["name"] ?? ""
      } else {
        let open = NSOpenPanel()
        open.canChooseDirectories = call.method == "directory"
        open.canChooseFiles = !open.canChooseDirectories
        if let types = args["types"], !types.isEmpty {
          open.allowedFileTypes = types.components(separatedBy: ",")
        }
        panel = open
      }
      panel.canCreateDirectories = true
      if !path.isEmpty { panel.directoryURL = URL(fileURLWithPath: path) }
      panel.beginSheetModal(for: self) { response in
        reply(response == .OK ? panel.url?.path : nil)
      }
    case "reveal":
      NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
      reply(nil)
    case "profiles":
      reply(defaults.string(forKey: "toolProfiles"))
    case "saveProfiles":
      defaults.set(args["profiles"], forKey: "toolProfiles")
      reply(nil)
    case "passwords", "savePasswords":
      do {
        var values = [String: String]()
        for key in ["Store", "Key"] {
          let account = "keystore\(key)Password:\(path)"
          if call.method == "savePasswords" {
            try save(account, password: args[key] ?? "")
          } else {
            values[key] = try read(account)
          }
        }
        reply(values)
      } catch {
        reply(FlutterError(code: "KEYCHAIN", message: error.localizedDescription, details: nil))
      }
    default:
      reply(FlutterMethodNotImplemented)
    }
  }

  /// 通过 account（密码类型及证书路径）定位与旧版兼容的钥匙串条目。
  private func query(_ account: String) -> [String: Any] {
    return [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service, kSecAttrAccount as String: account]
  }

  /// 读取 account 对应的密码。未保存时返回空字符串。
  private func read(_ account: String) throws -> String {
    var request = query(account)
    request[kSecReturnData as String] = true
    var item: CFTypeRef?
    let status = SecItemCopyMatching(request as CFDictionary, &item)
    if status == errSecItemNotFound { return "" }
    guard status == errSecSuccess, let data = item as? Data else {
      throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
    }
    return String(data: data, encoding: .utf8) ?? ""
  }

  /// 将 password 写入 account。先更新已有记录，避免保存失败时删除原密码。
  private func save(_ account: String, password: String) throws {
    var request = query(account)
    let data = [kSecValueData as String: Data(password.utf8)]
    var status = SecItemUpdate(request as CFDictionary, data as CFDictionary)
    if status == errSecItemNotFound {
      request[kSecValueData as String] = Data(password.utf8)
      status = SecItemAdd(request as CFDictionary, nil)
    }
    if status != errSecSuccess {
      throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
    }
  }
}
