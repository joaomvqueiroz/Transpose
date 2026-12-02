import Flutter
import UIKit
import WebKit

/// Selectors implemented by `TransponoGeckoBridge` (apps/mobile/ios/gecko),
/// which lives in TransponoGecko.framework. The ObjC names are pinned on both
/// sides so this plugin can call it without linking Gecko.
@objc(TransponoGeckoHost)
protocol TransponoGeckoHost: NSObjectProtocol {
  @objc(view) var view: UIView { get }
  @objc(currentUrl) var currentUrl: String? { get }
  @objc(canGoBack) var canGoBack: Bool { get }
  @objc(load:) func load(_ url: String)
  @objc(reload) func reload()
  @objc(goBack) func goBack()
  @objc(evaluate:completion:) func evaluate(
    _ code: String, completion: @escaping (Any?, String?) -> Void)
  @objc(setActive:) func setActive(_ active: Bool)
  @objc(setBackground:) func setBackground(_ color: UIColor)
  @objc(setDecisionHandler:) func setDecisionHandler(
    _ handler: ((String, Bool, @escaping (Bool) -> Void) -> Void)?)
  @objc(close) func close()
}

private enum GeckoBridge {
  typealias EventSink = @convention(block) (NSString, NSDictionary) -> Void
  typealias Factory = @convention(c) (AnyObject, Selector, EventSink) -> AnyObject?
  typealias Flag = @convention(c) (AnyObject, Selector) -> Bool

  static var bridgeClass: AnyClass? { NSClassFromString("TransponoGeckoBridge") }

  static var isRunning: Bool {
    guard let cls = bridgeClass as AnyObject? else { return false }
    let selector = NSSelectorFromString("isRunning")
    guard cls.responds(to: selector), let imp = cls.method(for: selector) else { return false }
    return unsafeBitCast(imp, to: Flag.self)(cls, selector)
  }

  typealias Stage = @convention(c) (AnyObject, Selector, NSArray) -> Int

  /// Hands cookies to `TransponoGeckoBridge.stageCookies:`; they are set in
  /// Gecko through the relay extension. Returns how many were staged.
  static func stage(_ cookies: [[String: Any]]) -> Int {
    guard isRunning, let cls = bridgeClass as AnyObject? else { return 0 }
    let selector = NSSelectorFromString("stageCookies:")
    guard cls.responds(to: selector), let imp = cls.method(for: selector) else { return 0 }
    return unsafeBitCast(imp, to: Stage.self)(cls, selector, cookies as NSArray)
  }

  /// google.com, google.pt, … and youtube.com, with or without subdomains.
  static func isGoogleSession(_ domain: String) -> Bool {
    let host = domain.hasPrefix(".") ? String(domain.dropFirst()) : domain
    if host == "youtube.com" || host.hasSuffix(".youtube.com") { return true }
    return host.range(
      of: #"(^|\.)google\.(com|[a-z]{2}|com?\.[a-z]{2})$"#, options: .regularExpression) != nil
  }

  /// spotify.com, with or without subdomains.
  static func isSpotifySession(_ domain: String) -> Bool {
    let host = domain.hasPrefix(".") ? String(domain.dropFirst()) : domain
    return host == "spotify.com" || host.hasSuffix(".spotify.com")
  }

  static func make(_ sink: @escaping EventSink) -> TransponoGeckoHost? {
    guard isRunning, let cls = bridgeClass as AnyObject? else { return nil }
    let selector = NSSelectorFromString("makeHostWithEventSink:")
    guard cls.responds(to: selector), let imp = cls.method(for: selector) else { return nil }
    guard let host = unsafeBitCast(imp, to: Factory.self)(cls, selector, sink) else { return nil }
    return unsafeBitCast(host, to: TransponoGeckoHost.self)
  }
}

public class GeckoViewPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "transpono/gecko_view", binaryMessenger: registrar.messenger())
    let plugin = GeckoViewPlugin(messenger: registrar.messenger())
    registrar.addMethodCallDelegate(plugin, channel: channel)
    registrar.register(
      GeckoPlatformViewFactory(plugin: plugin), withId: "transpono/gecko_view")
  }

  private let messenger: FlutterBinaryMessenger
  private var hosts: [Int: TransponoGeckoHost] = [:]
  private var channels: [Int: FlutterMethodChannel] = [:]
  private var nextId = 1

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
  }

  func host(_ id: Int) -> TransponoGeckoHost? { hosts[id] }

  /// Whether each session's view takes touches (see "setTouchable").
  private(set) var touchable: [Int: Bool] = [:]
  private let views = NSMapTable<NSNumber, GeckoPlatformView>.strongToWeakObjects()

  func register(_ view: GeckoPlatformView, id: Int) {
    views.setObject(view, forKey: NSNumber(value: id))
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    if call.method == "isAvailable" {
      result(GeckoBridge.isRunning)
      return
    }
    if call.method == "create" {
      create(result)
      return
    }
    if call.method == "importWebKitSession" {
      importWebKitSession(spotify: (args["scope"] as? String) == "spotify", result)
      return
    }
    guard let id = (args["id"] as? NSNumber)?.intValue, let host = hosts[id] else {
      result(FlutterError(code: "NO_SESSION", message: "Sessão Gecko inexistente.", details: nil))
      return
    }
    switch call.method {
    case "load":
      guard let url = args["url"] as? String else {
        result(FlutterError(code: "BAD_URL", message: nil, details: nil))
        return
      }
      host.load(url)
      result(nil)
    case "reload":
      host.reload()
      result(nil)
    case "goBack":
      host.goBack()
      result(nil)
    case "canGoBack":
      result(host.canGoBack)
    case "currentUrl":
      result(host.currentUrl)
    case "evaluate":
      let code = args["code"] as? String ?? ""
      host.evaluate(code) { value, error in
        DispatchQueue.main.async {
          if let error {
            let noContext = error.hasPrefix("NO_CONTEXT")
            result(FlutterError(
              code: noContext ? "NO_CONTEXT" : "JS_ERROR", message: error, details: nil))
          } else {
            result(value is NSNull ? nil : value)
          }
        }
      }
    case "setActive":
      host.setActive((args["active"] as? Bool) ?? true)
      result(nil)
    case "setTouchable":
      // A page drawn smaller and clipped (the app's mini player) keeps its
      // full-size native view, and iOS sends that view every touch inside
      // its frame, clipped or not: the page under it never got them.
      let on = (args["touchable"] as? Bool) ?? true
      touchable[id] = on
      views.object(forKey: NSNumber(value: id))?.setTouchable(on)
      result(nil)
    case "setBackgroundColor":
      let argb = (args["color"] as? NSNumber)?.uint32Value ?? 0xFF000000
      host.setBackground(UIColor(
        red: CGFloat((argb >> 16) & 0xFF) / 255,
        green: CGFloat((argb >> 8) & 0xFF) / 255,
        blue: CGFloat(argb & 0xFF) / 255,
        alpha: CGFloat((argb >> 24) & 0xFF) / 255))
      result(nil)
    case "setDecisions":
      let enabled = (args["enabled"] as? Bool) ?? false
      if enabled, let channel = channels[id] {
        host.setDecisionHandler { url, isMainFrame, decide in
          DispatchQueue.main.async {
            channel.invokeMethod("loadRequest", arguments: ["url": url, "isMainFrame": isMainFrame]) {
              response in
              decide((response as? Bool) ?? true)
            }
          }
        }
      } else {
        host.setDecisionHandler(nil)
      }
      result(nil)
    case "dispose":
      host.close()
      hosts.removeValue(forKey: id)
      channels.removeValue(forKey: id)
      touchable.removeValue(forKey: id)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Google sign-in works in Safari's engine but not in Gecko without JIT:
  /// copy the Google/YouTube cookies of the default WebKit store (where the
  /// app's WKWebViews keep them) into Gecko. Result: how many were staged.
  ///
  /// With `spotify`, the Spotify cookies instead (its sign-in check refuses
  /// this engine too); nothing is staged unless the session cookie is there.
  private func importWebKitSession(spotify: Bool, _ result: @escaping FlutterResult) {
    WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
      let wanted = cookies.filter {
        spotify
          ? GeckoBridge.isSpotifySession($0.domain) : GeckoBridge.isGoogleSession($0.domain)
      }
      if spotify && !wanted.contains(where: { $0.name == "sp_dc" && !$0.value.isEmpty }) {
        DispatchQueue.main.async { result(0) }
        return
      }
      let list: [[String: Any]] = wanted
        .map { cookie in
          var item: [String: Any] = [
            "name": cookie.name,
            "value": cookie.value,
            "domain": cookie.domain,
            "path": cookie.path.isEmpty ? "/" : cookie.path,
            "secure": cookie.isSecure,
            "httpOnly": cookie.isHTTPOnly,
          ]
          if let expires = cookie.expiresDate { item["expirationDate"] = expires.timeIntervalSince1970 }
          switch cookie.sameSitePolicy {
          case .some(.sameSiteStrict): item["sameSite"] = "strict"
          case .some(.sameSiteLax): item["sameSite"] = "lax"
          default: item["sameSite"] = cookie.isSecure ? "no_restriction" : "unspecified"
          }
          return item
        }
      DispatchQueue.main.async { result(GeckoBridge.stage(list)) }
    }
  }

  private func create(_ result: @escaping FlutterResult) {
    let id = nextId
    nextId += 1
    let channel = FlutterMethodChannel(
      name: "transpono/gecko_view/\(id)", binaryMessenger: messenger)
    let sink: GeckoBridge.EventSink = { name, payload in
      DispatchQueue.main.async {
        channel.invokeMethod(name as String, arguments: payload)
      }
    }
    guard let host = GeckoBridge.make(sink) else {
      result(FlutterError(
        code: "UNAVAILABLE", message: "O motor Gecko não está nesta versão da app.", details: nil))
      return
    }
    hosts[id] = host
    channels[id] = channel
    result(id)
  }
}

final class GeckoPlatformViewFactory: NSObject, FlutterPlatformViewFactory {
  private weak var plugin: GeckoViewPlugin?

  init(plugin: GeckoViewPlugin) {
    self.plugin = plugin
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?)
    -> FlutterPlatformView
  {
    let id = ((args as? [String: Any])?["id"] as? NSNumber)?.intValue ?? -1
    let view = GeckoPlatformView(host: plugin?.host(id))
    plugin?.register(view, id: id)
    view.setTouchable(plugin?.touchable[id] ?? true)
    return view
  }
}

/// Applies the touch setting to the view Flutter wraps it in as soon as it
/// is placed there (Flutter's touch-intercepting view is its superview).
final class GeckoContainerView: UIView {
  var touchable = true {
    didSet {
      if touchable != oldValue {
        // Not touchable = drawn small in the app's mini player: the page
        // keeps the size it has now, so Flutter can shrink this view to the
        // video's area (iOS gives a platform view every touch in its frame)
        // without the page turning into YouTube's paused tiny player.
        keptSize = touchable ? nil : engineView?.frame.size
        setNeedsLayout()
      }
      apply()
    }
  }

  /// The engine's view, sized here rather than by autoresizing.
  weak var engineView: UIView?
  private var keptSize: CGSize?

  override func didMoveToSuperview() {
    super.didMoveToSuperview()
    apply()
  }

  // Flutter may move the wrappers into a new clipping view (no new
  // superview for this one, but a new window path).
  override func didMoveToWindow() {
    super.didMoveToWindow()
    apply()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    if let engineView {
      var size = bounds.size
      if let kept = keptSize {
        size = CGSize(width: max(size.width, kept.width), height: max(size.height, kept.height))
      }
      engineView.frame = CGRect(origin: .zero, size: size)
    }
    apply()
  }

  private func apply() {
    isUserInteractionEnabled = touchable
    // Flutter wraps a platform view in a touch-intercepting view, itself in
    // a clipping view sized to the platform view. UIKit hands a touch to the
    // deepest view whose bounds contain it, and returns a wrapper itself
    // when none of its subviews takes it, so every wrapper up to Flutter's
    // own view is switched off; only then does the touch reach the view
    // under them (the browse page).
    var view = superview
    while let wrapper = view {
      // Flutter's own view is its view controller's root view: never off.
      if wrapper.next is UIViewController || wrapper is UIWindow { break }
      wrapper.isUserInteractionEnabled = touchable
      view = wrapper.superview
    }
  }
}

final class GeckoPlatformView: NSObject, FlutterPlatformView {
  private let container = GeckoContainerView()
  private let host: TransponoGeckoHost?

  func setTouchable(_ on: Bool) { container.touchable = on }

  init(host: TransponoGeckoHost?) {
    self.host = host
    super.init()
    container.backgroundColor = .black
    // The page may be larger than this view (see GeckoContainerView.touchable).
    container.clipsToBounds = true
    guard let host else { return }
    let engineView = host.view
    engineView.removeFromSuperview()
    engineView.frame = container.bounds
    engineView.autoresizingMask = []
    container.addSubview(engineView)
    container.engineView = engineView
    host.setActive(true)
  }

  func view() -> UIView { container }
}
