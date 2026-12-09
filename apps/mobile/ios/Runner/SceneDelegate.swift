import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  /// Engine owned by the scene when Gecko, not FlutterAppDelegate, is the
  /// UIApplication delegate (Gecko builds). Plugins register on it here because
  /// FlutterAppDelegate's implicit-engine callback never runs in that mode.
  private var geckoModeEngine: FlutterEngine?
  private var glassBar: TransponoGlassBar?

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    guard !(UIApplication.shared.delegate is FlutterAppDelegate),
      let windowScene = scene as? UIWindowScene
    else {
      super.scene(scene, willConnectTo: session, options: connectionOptions)
      // WebKit builds (and Gecko builds whose engine did not start): the
      // same system glass bar, on the storyboard's Flutter view. Without it
      // the page's own CSS imitation was all the iPhone showed.
      if let window = self.window,
        let controller = window.rootViewController as? FlutterViewController
      {
        glassBar = TransponoGlassBar(window: window, messenger: controller.binaryMessenger)
      }
      return
    }
    let engine = FlutterEngine(name: "transpono")
    engine.run()
    GeneratedPluginRegistrant.register(with: engine)
    TransponoNative.register(with: engine)
    geckoModeEngine = engine
    let controller = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
    let window = self.window ?? UIWindow(windowScene: windowScene)
    window.rootViewController = controller
    window.makeKeyAndVisible()
    self.window = window
    glassBar = TransponoGlassBar(window: window, messenger: engine.binaryMessenger)
  }
}

/// The bottom bar over the YouTube pages, made of the system's own glass
/// (iOS 26): it bends and blurs what is behind it, edges included, which a
/// page cannot do. Flutter says when it shows, which tab is the current one
/// and the account picture; taps go back to Flutter (channel
/// `transpono/glass_bar`).
final class TransponoGlassBar: NSObject {
  private static let names = ["home", "shorts", "adjust", "you"]

  private let channel: FlutterMethodChannel
  private weak var window: UIWindow?
  private var bar: UIView?
  private var buttons: [String: UIButton] = [:]
  // YouTube Music: the app's flat bar instead of the glass one.
  private var flat: UIView?
  private var flatButtons: [String: UIButton] = [:]
  private var shorts: [String: UIImage] = [:]
  private var avatar: UIImage?
  private var avatarURL = ""
  private var selected = ""
  private var music = false
  private var shown = false

  init(window: UIWindow, messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "transpono/glass_bar", binaryMessenger: messenger)
    self.window = window
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "available":
        if #available(iOS 26.0, *) { result(true) } else { result(false) }
      case "icons":
        self?.setIcons(call.arguments as? [String: Any] ?? [:])
        result(nil)
      case "update":
        self?.update(call.arguments as? [String: Any] ?? [:])
        result(nil)
      case "shake":
        self?.shake(call.arguments as? String ?? "")
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func setIcons(_ icons: [String: Any]) {
    for (name, value) in icons {
      guard let data = (value as? FlutterStandardTypedData)?.data,
        let image = UIImage(data: data, scale: 3.6)
      else { continue }
      shorts[name] = image.withRenderingMode(.alwaysTemplate)
    }
    refreshIcons()
  }

  private func update(_ state: [String: Any]) {
    guard #available(iOS 26.0, *), let window = window else { return }
    let requested = state["visible"] as? Bool ?? false
    music = state["music"] as? Bool ?? false
    selected = state["selected"] as? String ?? ""
    // YouTube Music: its own flat bar, the glass one away (and back).
    if flat == nil && requested && music { buildFlat(in: window) }
    if let flat = flat {
      let on = requested && music
      window.bringSubviewToFront(flat)
      flat.isUserInteractionEnabled = on
      if (flat.alpha == 1) != on {
        UIView.animate(withDuration: 0.22) { flat.alpha = on ? 1 : 0 }
      }
      refreshFlat()
    }
    let visible = requested && !music
    if bar == nil {
      if !visible { return }
      build(in: window)
    }
    guard let bar = bar else { return }
    window.bringSubviewToFront(bar)
    bar.overrideUserInterfaceStyle = (state["dark"] as? Bool ?? true) ? .dark : .light
    selected = state["selected"] as? String ?? ""
    music = state["music"] as? Bool ?? false
    let url = state["avatar"] as? String ?? ""
    if url != avatarURL {
      avatarURL = url
      avatar = nil
      loadAvatar(url)
    }
    refreshIcons()
    if visible != shown {
      shown = visible
      bar.isUserInteractionEnabled = visible
      UIView.animate(withDuration: 0.22) {
        bar.alpha = visible ? 1 : 0
        bar.transform = visible ? .identity : CGAffineTransform(translationX: 0, y: 90)
      }
    }
  }

  @available(iOS 26.0, *)
  private func build(in window: UIWindow) {
    let effect = UIGlassEffect(style: .regular)
    effect.isInteractive = true
    // Still glass, but dark, as the YouTube app's bar is.
    effect.tintColor = UIColor.black.withAlphaComponent(0.5)
    let glass = UIVisualEffectView(effect: effect)
    glass.translatesAutoresizingMaskIntoConstraints = false
    glass.cornerConfiguration = .capsule()
    glass.alpha = 0
    glass.transform = CGAffineTransform(translationX: 0, y: 90)
    window.addSubview(glass)
    let safe = window.safeAreaLayoutGuide
    // As the YouTube app's bar (measured on the iPhone, 09/12/2026): 35
    // points from each side, 60 tall, its bottom 26 points above the
    // screen's edge (a little into the home indicator's band).
    NSLayoutConstraint.activate([
      glass.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 35),
      glass.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -35),
      glass.bottomAnchor.constraint(equalTo: window.bottomAnchor, constant: -26),
      glass.heightAnchor.constraint(equalToConstant: 60),
    ])
    let row = UIStackView()
    row.axis = .horizontal
    row.distribution = .fillEqually
    row.spacing = 10
    row.translatesAutoresizingMaskIntoConstraints = false
    glass.contentView.addSubview(row)
    glass.contentView.isUserInteractionEnabled = true
    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: glass.contentView.leadingAnchor, constant: 5),
      row.trailingAnchor.constraint(equalTo: glass.contentView.trailingAnchor, constant: -5),
      row.topAnchor.constraint(equalTo: glass.contentView.topAnchor, constant: 6),
      row.bottomAnchor.constraint(equalTo: glass.contentView.bottomAnchor, constant: -6),
    ])
    for name in TransponoGlassBar.names {
      let button = UIButton(type: .system)
      button.tintColor = .label
      button.layer.cornerRadius = 24
      button.layer.cornerCurve = .continuous
      button.imageView?.contentMode = .scaleAspectFit
      button.addAction(
        UIAction { [weak self] _ in self?.channel.invokeMethod("tap", arguments: name) },
        for: .touchUpInside)
      row.addArrangedSubview(button)
      buttons[name] = button
    }
    bar = glass
  }

  private func symbol(_ name: String) -> UIImage? {
    UIImage(
      systemName: name,
      withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .medium))
  }

  private func refreshIcons() {
    guard !buttons.isEmpty else { return }
    // YouTube's own home icon (sent by the app), the system's as a fallback.
    let home = shorts[selected == "home" ? "homeFilled" : "homeOutline"]
    buttons["home"]?.setImage(
      home ?? symbol(selected == "home" ? "house.fill" : "house"), for: .normal)
    buttons["adjust"]?.setImage(symbol("slider.horizontal.3"), for: .normal)
    if music {
      // YouTube Music: explore and the library in the same two places.
      buttons["shorts"]?.setImage(
        symbol(selected == "shorts" ? "safari.fill" : "safari"), for: .normal)
      buttons["you"]?.setImage(
        symbol(selected == "you" ? "music.note.square.stack.fill" : "music.note.square.stack"),
        for: .normal)
    } else {
      let reel = shorts[selected == "shorts" ? "shortsFilled" : "shortsOutline"]
      buttons["shorts"]?.setImage(reel ?? symbol("play.square.stack"), for: .normal)
      buttons["you"]?.setImage(avatar ?? symbol("person.crop.circle"), for: .normal)
    }
    for (name, button) in buttons {
      button.backgroundColor =
        name == selected ? UIColor.label.withAlphaComponent(0.16) : .clear
    }
  }

  /// The YouTube Music app's bar (measured on the iPhone, 09/12/2026): the
  /// screen's full width, #212121 with a darker line on top, 48 points of
  /// tabs over the home indicator's band; four tabs, each an icon over a
  /// 10 point label, all #F1F1F1, the open one's icon filled. «Upgrade» is
  /// Transpono's adjustments.
  private static let flatTabs: [(name: String, title: String)] = [
    ("home", "Início"), ("shorts", "Pesquisar"), ("you", "Biblioteca"), ("adjust", "Ajustes"),
  ]

  private func buildFlat(in window: UIWindow) {
    let view = UIView()
    view.backgroundColor = UIColor(white: 33 / 255, alpha: 1)
    view.translatesAutoresizingMaskIntoConstraints = false
    view.alpha = 0
    window.addSubview(view)
    let line = UIView()
    line.backgroundColor = UIColor(white: 29 / 255, alpha: 1)
    line.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(line)
    let row = UIStackView()
    row.axis = .horizontal
    row.distribution = .fillEqually
    row.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(row)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: window.leadingAnchor),
      view.trailingAnchor.constraint(equalTo: window.trailingAnchor),
      view.bottomAnchor.constraint(equalTo: window.bottomAnchor),
      view.topAnchor.constraint(equalTo: window.safeAreaLayoutGuide.bottomAnchor, constant: -48),
      line.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      line.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      line.topAnchor.constraint(equalTo: view.topAnchor),
      line.heightAnchor.constraint(equalToConstant: 1),
      row.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      row.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      row.topAnchor.constraint(equalTo: view.topAnchor, constant: 4),
      row.heightAnchor.constraint(equalToConstant: 44),
    ])
    for tab in TransponoGlassBar.flatTabs {
      var config = UIButton.Configuration.plain()
      config.imagePlacement = .top
      config.imagePadding = 4
      config.contentInsets = .zero
      config.baseForegroundColor = UIColor(white: 241 / 255, alpha: 1)
      var title = AttributedString(tab.title)
      title.font = UIFont.systemFont(ofSize: 10, weight: .medium)
      config.attributedTitle = title
      let button = UIButton(configuration: config)
      let name = tab.name
      button.accessibilityLabel = tab.title
      button.addAction(
        UIAction { [weak self] _ in self?.channel.invokeMethod("tap", arguments: name) },
        for: .touchUpInside)
      row.addArrangedSubview(button)
      flatButtons[name] = button
    }
    flat = view
  }

  private func flatSymbol(_ name: String) -> UIImage? {
    UIImage(
      systemName: name,
      withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular))
  }

  private func refreshFlat() {
    guard !flatButtons.isEmpty else { return }
    let images: [String: UIImage?] = [
      "home": shorts[selected == "home" ? "homeFilled" : "homeOutline"]
        ?? flatSymbol(selected == "home" ? "house.fill" : "house"),
      "shorts": flatSymbol("magnifyingglass"),
      "you": flatSymbol(selected == "you" ? "bookmark.fill" : "bookmark"),
      "adjust": flatSymbol("slider.horizontal.3"),
    ]
    for (name, button) in flatButtons {
      var config = button.configuration
      config?.image = images[name] ?? nil
      button.configuration = config
    }
  }

  /// A quick side-to-side shake of one button: "not now".
  private func shake(_ name: String) {
    guard let button = (music ? flatButtons[name] : nil) ?? buttons[name] else { return }
    let wobble = CAKeyframeAnimation(keyPath: "transform.translation.x")
    wobble.values = [0, -7, 7, -5, 5, -2, 0]
    wobble.duration = 0.32
    button.layer.add(wobble, forKey: "shake")
    UINotificationFeedbackGenerator().notificationOccurred(.warning)
  }

  private func loadAvatar(_ text: String) {
    guard let url = URL(string: text), url.scheme == "https" else { return }
    URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
      guard let data = data, let image = UIImage(data: data) else { return }
      let side: CGFloat = 24
      let round = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
        let box = CGRect(x: 0, y: 0, width: side, height: side)
        UIBezierPath(ovalIn: box).addClip()
        image.draw(in: box)
      }.withRenderingMode(.alwaysOriginal)
      DispatchQueue.main.async {
        guard let self = self, self.avatarURL == text else { return }
        self.avatar = round
        self.refreshIcons()
      }
    }.resume()
  }
}
