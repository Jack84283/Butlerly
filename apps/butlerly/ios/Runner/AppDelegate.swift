import Flutter
import ImageIO
import LocalAuthentication
import PDFKit
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let appLock = MobileAppLock()
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let appLockChannel = FlutterMethodChannel(
      name: "butlerly/app_lock",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    appLock.channel = appLockChannel
    let launchMark = FlutterDartProject.lookupKey(
      forAsset: "assets/branding/butlerly_258_abacus_transparent.png"
    )
    appLock.coverLogo = UIImage(contentsOfFile: Bundle.main.bundlePath + "/" + launchMark)
    engineBridge.applicationRegistrar.register(
      AppLockFrameFactory(lock: appLock), withId: "butlerly/app_lock_frame"
    )
    appLockChannel.setMethodCallHandler { [appLock] call, result in
      appLock.handle(call, result: result)
    }
    let storageChannel = FlutterMethodChannel(
      name: "butlerly/storage_capacity",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    storageChannel.setMethodCallHandler { call, result in
      if call.method == "availableBytes" || call.method == "filesystemId" {
        guard let args = call.arguments as? [String: Any],
              let storagePath = args["path"] as? String else {
          result(FlutterError(code: "invalid_path", message: "Storage path required.", details: nil))
          return
        }
        do {
          let info = try FileManager.default.attributesOfFileSystem(forPath: storagePath)
          if call.method == "availableBytes" {
            result((info[.systemFreeSize] as? NSNumber)?.int64Value)
          } else {
            result((info[.systemNumber] as? NSNumber)?.stringValue)
          }
        } catch {
          result(FlutterError(code: "storage_unavailable", message: "Cannot read filesystem metadata.", details: nil))
        }
        return
      }
      if call.method == "publishNoReplace" {
        guard let args = call.arguments as? [String: Any],
              let source = args["source"] as? String,
              let destination = args["destination"] as? String else {
          result(FlutterError(code: "invalid_path", message: "Source and destination required.", details: nil))
          return
        }
        do {
          // FileManager creates a hard link atomically and refuses an existing
          // destination; a rename would overwrite a competing receipt.
          try FileManager.default.linkItem(atPath: source, toPath: destination)
          result(nil)
        } catch {
          result(FlutterError(code: "publish_failed", message: "Atomic no-replace publication failed.", details: nil))
        }
        return
      }
      result(FlutterMethodNotImplemented)
    }
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ButlerlyLocalOcr") else { return }
    let channel = FlutterMethodChannel(name: "butlerly/local_ocr", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      if call.method == "availability" {
        result(true)
        return
      }
      guard call.method == "recognizeText" else { result(FlutterMethodNotImplemented); return }
      guard let arguments = call.arguments as? [String: Any], let path = arguments["path"] as? String else {
        result(FlutterError(code: "invalid_arguments", message: "A local image path is required.", details: nil)); return
      }
      Self.recognizeText(
        at: path,
        receiptGeometry: arguments["receiptGeometry"] as? Bool == true,
        receiptIntent: arguments["intent"] as? String == "receipt",
        result: result
      )
    }
  }

  static func recognizeText(
    at path: String,
    receiptGeometry: Bool = false,
    receiptIntent: Bool = false,
    result: @escaping FlutterResult
  ) {
    let url = URL(fileURLWithPath: path)
    let extensionName = url.pathExtension.lowercased()
    let safeFormat = ["jpg", "jpeg", "png", "heic", "heif", "pdf"].contains(extensionName)
      ? extensionName : "other"
    debugLog("started sourceFormat=\(safeFormat)")
    DispatchQueue.global(qos: .userInitiated).async {
      if url.pathExtension.lowercased() == "pdf", let document = PDFDocument(url: url) {
        do {
          var all: [[String: Any]] = []
          var visionObservationCount = 0
          for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let scale = min(3.0, max(1.0, 2200.0 / max(bounds.width, bounds.height)))
            let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
            let renderer = UIGraphicsImageRenderer(size: size)
            let image = renderer.image { context in
              UIColor.white.setFill(); context.fill(CGRect(origin: .zero, size: size))
              context.cgContext.translateBy(x: 0, y: size.height)
              context.cgContext.scaleBy(x: scale, y: -scale)
              page.draw(with: .mediaBox, to: context.cgContext)
            }
            guard let cgImage = image.cgImage else { continue }
            let pageRequest = configuredRequest()
            try VNImageRequestHandler(cgImage: cgImage).perform([pageRequest])
            visionObservationCount += pageRequest.results?.count ?? 0
            let pageRows = structuredObservations(pageRequest.results ?? [], pageIndex: pageIndex)
            all.append(contentsOf: pageRows)
          }
          finish(
            result,
            payload: payload(
              observations: all,
              sourceKind: "pdf",
              sourceOpened: true,
              pageCount: document.pageCount,
              visionObservationCount: visionObservationCount
            )
          )
        } catch {
          fail(result, code: "ocr_failed", stage: "visionRecognition")
        }
        return
      }

      guard let image = UIImage(contentsOfFile: path), let cgImage = image.cgImage else {
        fail(result, code: "image_open_failed", stage: "imageOpen")
        return
      }
      let orientation = cgOrientation(image.imageOrientation)
      debugLog(
        "imageOpened pixels=\(cgImage.width)x\(cgImage.height) orientation=\(orientationName(image.imageOrientation))"
      )
      do {
        // EXIF orientation is not always reliable: a sideways paper receipt
        // may be stored as "up". Keep the original file untouched and retry
        // quarter-turns only when the first OCR pass lacks receipt evidence.
        var bestResults = [VNRecognizedTextObservation]()
        var bestOrientation = orientation
        var bestTurn = 0
        var bestScore = -Double.infinity
        var completedPass = false
        var attemptedOrientation = orientation
        for turn in 0..<(receiptIntent ? 4 : 1) {
          let candidateRequest = configuredRequest()
          do {
            try VNImageRequestHandler(
              cgImage: cgImage,
              orientation: attemptedOrientation,
              options: [:]
            ).perform([candidateRequest])
          } catch {
            attemptedOrientation = quarterTurn(attemptedOrientation)
            continue
          }
          completedPass = true
          let candidateResults = candidateRequest.results ?? []
          let score = receiptRecognitionScore(candidateResults)
          if score > bestScore {
            bestScore = score
            bestResults = candidateResults
            bestOrientation = attemptedOrientation
            bestTurn = turn
          }
          // Payment cards and statements retain the original single-pass
          // path; receipt photos retry only when the first pass is weak.
          if !receiptIntent || (turn == 0 && hasStrongReceiptEvidence(candidateResults)) { break }
          attemptedOrientation = quarterTurn(attemptedOrientation)
        }
        guard completedPass else {
          fail(result, code: "ocr_failed", stage: "visionRecognition")
          return
        }
        debugLog("selectedOrientation quarterTurns=\(bestTurn)")
        var observations = structuredObservations(bestResults, pageIndex: 0)
        if receiptGeometry {
          annotateRaisedCents(in: &observations, image: cgImage, orientation: bestOrientation)
        }
        finish(
          result,
          payload: payload(
            observations: observations,
            sourceKind: "image",
            sourceOpened: true,
            pageCount: 1,
            visionObservationCount: bestResults.count,
            pixelWidth: bestTurn % 2 == 0 ? cgImage.width : cgImage.height,
            pixelHeight: bestTurn % 2 == 0 ? cgImage.height : cgImage.width,
            orientation: "\(orientationName(image.imageOrientation))+quarterTurn\(bestTurn)"
          )
        )
      } catch {
        fail(result, code: "ocr_failed", stage: "visionRecognition")
      }
    }
  }

  /// Vision's accurate mode can merge superscript cents into the dollar token.
  /// Compare the same token in fast mode, which provides glyph-level bounds.
  private static func annotateRaisedCents(
    in rows: inout [[String: Any]],
    image: CGImage,
    orientation: CGImagePropertyOrientation
  ) {
    let strings = rows.compactMap { $0["text"] as? String }
    let isTransaction = strings.contains {
      $0.range(
        of: #"transaction details|posted on|on your statement as"#,
        options: [.regularExpression, .caseInsensitive]
      ) != nil
    }
    let pattern = #"^(?:Amount\s*:?\s*)?\$[0-9]{3,6}$"#
    guard isTransaction, strings.contains(where: {
      $0.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }) else { return }

    let request = configuredRequest()
    request.recognitionLevel = .fast
    let handler = VNImageRequestHandler(cgImage: image, orientation: orientation, options: [:])
    guard (try? handler.perform([request])) != nil else { return }

    for result in request.results ?? [] {
      guard let candidate = result.topCandidates(1).first,
            candidate.string.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil,
            hasRaisedCents(candidate) else { continue }
      let box = result.boundingBox
      let positions = rows.indices.filter { index in
        guard rows[index]["text"] as? String == candidate.string,
              let left = rows[index]["left"] as? Double,
              let top = rows[index]["top"] as? Double,
              let width = rows[index]["width"] as? Double,
              let height = rows[index]["height"] as? Double else { return false }
        let original = CGRect(x: left, y: 1 - top - height, width: width, height: height)
        let overlap = original.intersection(box)
        return overlap.width * overlap.height > original.width * original.height * 0.6
      }
      if positions.count == 1 {
        rows[positions[0]]["hasRaisedCents"] = true
      }
    }
  }

  private static func hasRaisedCents(_ candidate: VNRecognizedText) -> Bool {
    let value = candidate.string
    var digits: [CGRect] = []
    guard let currencySign = value.firstIndex(of: "$") else { return false }
    for index in value.indices where index > currencySign {
      let end = value.index(after: index)
      guard let glyph = try? candidate.boundingBox(for: index..<end),
            glyph.boundingBox.height > 0 else { return false }
      digits.append(glyph.boundingBox)
    }
    let dollars = digits.dropLast(2)
    let cents = digits.suffix(2)
    guard let shortestDollar = dollars.map(\.height).min(),
          let highestDollarBaseline = dollars.map(\.minY).max(),
          let firstCent = cents.first,
          let lastCent = cents.last,
          firstCent.maxX <= lastCent.minX,
          abs(firstCent.minY - lastCent.minY) <= shortestDollar * 0.15 else {
      return false
    }
    return cents.allSatisfy {
      $0.height <= shortestDollar * 0.8 &&
      $0.minY >= highestDollarBaseline + shortestDollar * 0.15
    }
  }

  /// Relative 90-degree turn of all EXIF orientations, including mirrors.
  private static func quarterTurn(
    _ orientation: CGImagePropertyOrientation
  ) -> CGImagePropertyOrientation {
    switch orientation {
    case .up: return .right
    case .right: return .down
    case .down: return .left
    case .left: return .up
    case .upMirrored: return .rightMirrored
    case .rightMirrored: return .downMirrored
    case .downMirrored: return .leftMirrored
    case .leftMirrored: return .upMirrored
    @unknown default: return .right
    }
  }

  private static func receiptRecognitionScore(
    _ rows: [VNRecognizedTextObservation]
  ) -> Double {
    let candidates = rows.compactMap { $0.topCandidates(1).first }
    let lines = candidates.map(\.string)
    let recognized = lines.joined(separator: "\n")
    let readable = lines.filter { $0.filter(\.isLetter).count >= 3 }.count
    var score = Double(readable) * 3.0
    score += candidates.reduce(0.0) { $0 + Double($1.confidence) }
    if recognized.range(of: #"\b(?:grand\s+)?total\b"#,
                        options: [.regularExpression, .caseInsensitive]) != nil {
      score += 35
    }
    if recognized.range(of: #"\bsubtotal\b"#,
                        options: [.regularExpression, .caseInsensitive]) != nil {
      score += 12
    }
    if recognized.range(of: #"\b(?:tax|costco|wholesale|transaction details)\b"#,
                        options: [.regularExpression, .caseInsensitive]) != nil {
      score += 10
    }
    if recognized.range(of: #"\b\d+[.,]\d{2}\b"#,
                        options: [.regularExpression]) != nil {
      score += 8
    }
    return score
  }

  private static func hasStrongReceiptEvidence(
    _ rows: [VNRecognizedTextObservation]
  ) -> Bool {
    let lines = rows.compactMap { $0.topCandidates(1).first?.string }
    guard lines.count >= 5 else { return false }
    let text = lines.joined(separator: "\n").lowercased()
    let hasAmount = text.range(of: #"\b\d+[.,]\d{2}\b"#,
                               options: .regularExpression) != nil
    let itemized = text.contains("total") && text.contains("subtotal")
    let transaction = text.contains("transaction details") ||
      text.contains("appears on your statement as")
    return hasAmount && (itemized || transaction)
  }

  private static func configuredRequest() -> VNRecognizeTextRequest {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    request.recognitionLanguages = ["en-US", "zh-Hans", "es-ES"]
    return request
  }

  private static func structuredObservations(
    _ observations: [VNRecognizedTextObservation],
    pageIndex: Int
  ) -> [[String: Any]] {
    observations.enumerated().compactMap { index, observation in
      guard let candidate = observation.topCandidates(1).first else { return nil }
      let box = observation.boundingBox
      return [
        "text": candidate.string,
        "confidence": Double(candidate.confidence),
        "left": Double(box.origin.x),
        "top": Double(1.0 - box.origin.y - box.size.height),
        "width": Double(box.size.width),
        "height": Double(box.size.height),
        "pageIndex": pageIndex,
        "order": index,
      ]
    }
  }

  private static func payload(
    observations: [[String: Any]],
    sourceKind: String,
    sourceOpened: Bool,
    pageCount: Int,
    visionObservationCount: Int? = nil,
    pixelWidth: Int? = nil,
    pixelHeight: Int? = nil,
    orientation: String? = nil
  ) -> [String: Any] {
    let lines = observations.compactMap { $0["text"] as? String }
    let confidences = observations.compactMap { $0["confidence"] as? Double }
    let confidenceMinimum = confidences.min()
    let confidenceMaximum = confidences.max()
    let confidenceAverage = confidences.isEmpty
      ? nil
      : confidences.reduce(0, +) / Double(confidences.count)
    let observationsWithBounds = observations.filter {
      (($0["width"] as? Double) ?? 0) > 0 && (($0["height"] as? Double) ?? 0) > 0
    }.count
    var diagnostics: [String: Any] = [
      "sourceKind": sourceKind,
      "sourceOpened": sourceOpened,
      "pageCount": pageCount,
      "observationCount": observations.count,
      "visionObservationCount": visionObservationCount ?? observations.count,
      "recognizedLineCount": lines.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count,
      "observationsWithBounds": observationsWithBounds,
    ]
    if let confidenceMinimum { diagnostics["confidenceMinimum"] = confidenceMinimum }
    if let confidenceAverage { diagnostics["confidenceAverage"] = confidenceAverage }
    if let confidenceMaximum { diagnostics["confidenceMaximum"] = confidenceMaximum }
    if let pixelWidth { diagnostics["pixelWidth"] = pixelWidth }
    if let pixelHeight { diagnostics["pixelHeight"] = pixelHeight }
    if let orientation { diagnostics["orientation"] = orientation }
    debugLog(
      "completed observations=\(observations.count) lines=\(lines.count) bounded=\(observationsWithBounds) confidenceMin=\(formatted(confidenceMinimum)) confidenceAvg=\(formatted(confidenceAverage)) confidenceMax=\(formatted(confidenceMaximum))"
    )
    return [
      "text": lines.joined(separator: "\n"),
      "lines": lines,
      "observations": observations,
      "diagnostics": diagnostics,
    ]
  }

  private static func finish(_ result: @escaping FlutterResult, payload: [String: Any]) {
    DispatchQueue.main.async { result(payload) }
  }

  private static func fail(_ result: @escaping FlutterResult, code: String, stage: String) {
    debugLog("failed stage=\(stage) code=\(code)")
    DispatchQueue.main.async {
      result(
        FlutterError(
          code: code,
          message: "Local text recognition failed.",
          details: ["stage": stage]
        )
      )
    }
  }

  private static func formatted(_ value: Double?) -> String {
    guard let value else { return "none" }
    return String(format: "%.3f", value)
  }

  private static func orientationName(_ orientation: UIImage.Orientation) -> String {
    switch orientation {
    case .down: return "down"
    case .left: return "left"
    case .right: return "right"
    case .upMirrored: return "upMirrored"
    case .downMirrored: return "downMirrored"
    case .leftMirrored: return "leftMirrored"
    case .rightMirrored: return "rightMirrored"
    default: return "up"
    }
  }

  private static func debugLog(_ message: String) {
    #if DEBUG
    print("ButlerlyLocalOcr \(message)")
    #endif
  }

  static func cgOrientation(_ orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
    switch orientation {
    case .down: return .down
    case .left: return .left
    case .right: return .right
    case .upMirrored: return .upMirrored
    case .downMirrored: return .downMirrored
    case .leftMirrored: return .leftMirrored
    case .rightMirrored: return .rightMirrored
    default: return .up
    }
  }
}

private final class AppLockFrameFactory: NSObject, FlutterPlatformViewFactory {
  private weak var lock: MobileAppLock?

  init(lock: MobileAppLock) {
    self.lock = lock
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    let values = args as? [String: Int]
    return AppLockFrame(
      frame: frame, lock: lock, epoch: values?["epoch"], attempt: values?["attempt"]
    )
  }
}

private final class AppLockFrame: UIView, FlutterPlatformView {
  private weak var lock: MobileAppLock?
  private let epoch: Int?
  private let attempt: Int?

  init(frame: CGRect, lock: MobileAppLock?, epoch: Int?, attempt: Int?) {
    self.lock = lock
    self.epoch = epoch
    self.attempt = attempt
    super.init(frame: frame)
    isUserInteractionEnabled = false
    isAccessibilityElement = false
    accessibilityElementsHidden = true
  }

  required init?(coder: NSCoder) { nil }

  func view() -> UIView { self }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    guard window != nil else { return }
    // Flutter attaches this hybrid view in the Core Animation transaction
    // that submits its frame. Run after the engine has left that transaction.
    DispatchQueue.main.async { [weak self] in
      guard let self, let window = self.window else { return }
      self.lock?.presentFrame(epoch: self.epoch, attempt: self.attempt, window: window)
    }
  }
}

private final class MobileAppLock: NSObject {
  private final class Challenge {
    let id: Int
    let context: LAContext
    let reply: FlutterResult
    var invalidated = false
    var cancelReplies: [FlutterResult] = []

    init(id: Int, context: LAContext, reply: @escaping FlutterResult) {
      self.id = id
      self.context = context
      self.reply = reply
    }
  }

  private struct Policy {
    let minutes: Int
    let background: Bool

    init?(_ wire: String) {
      let parts = wire.split(separator: ":", omittingEmptySubsequences: false)
      guard parts.count == 3, parts[0] == "enrolled-v2",
            let minutes = Int(parts[1]), [1, 5, 15, 30].contains(minutes),
            String(minutes) == parts[1], parts[2] == "0" || parts[2] == "1" else { return nil }
      self.minutes = minutes
      background = parts[2] == "1"
    }
  }
  private var acceptanceEnrollmentEnabled = false
  private var active: Challenge?
  private var privacyAttached = false
  private var privacyEpoch = 0
  private var deviceLockEpoch = 0
  private var privacyCover: UIView?
  private var expectedAttempt: Int?
  private var retryButton: UIButton?
  private var showRetry: DispatchWorkItem?
  private var coverBackground = UIColor.systemBackground
  private var coverForeground = UIColor.label
  private var coverTitle = "Butlerly"
  private var coverTitleSize: CGFloat = 36
  private var coverTagline = "YOUR MONEY. YOUR DEVICE. YOUR CONTROL."
  private var coverTaglineColor: UIColor?
  private var coverTaglineSize: CGFloat = 14
  private var retryLabel = "Try again"
  private weak var workspaceView: UIView?
  private var workspaceAccessibilityHidden = false
  private var resumedAt = ProcessInfo.processInfo.systemUptime
  var channel: FlutterMethodChannel?
  var coverLogo: UIImage?

  override init() {
    super.init()
    NotificationCenter.default.addObserver(
      self, selector: #selector(sceneBackgrounded(_:)),
      name: UIScene.didEnterBackgroundNotification, object: nil
    )
    NotificationCenter.default.addObserver(
      self, selector: #selector(concealScene(_:)),
      name: UIScene.willDeactivateNotification, object: nil
    )
    NotificationCenter.default.addObserver(
      self, selector: #selector(sceneActivated(_:)),
      name: UIScene.didActivateNotification, object: nil
    )
    NotificationCenter.default.addObserver(
      self, selector: #selector(deviceLocked),
      name: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil
    )
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any]
    switch call.method {
    case "foregroundState":
      privacyAttached = true
      expectedAttempt = arguments?["attempt"] as? Int
      trace("workspace state read")
      result(["privacy": privacyEpoch, "deviceLock": deviceLockEpoch, "covered": privacyCover != nil])
    case "configurePrivacyCover":
      if let value = arguments?["background"] as? NSNumber {
        coverBackground = color(value)
      }
      if let value = arguments?["foreground"] as? NSNumber {
        coverForeground = color(value)
      }
      coverTitle = arguments?["title"] as? String ?? coverTitle
      coverTitleSize = (arguments?["titleSize"] as? NSNumber).map { CGFloat($0.doubleValue) } ?? coverTitleSize
      coverTagline = arguments?["tagline"] as? String ?? coverTagline
      coverTaglineColor = (arguments?["taglineColor"] as? NSNumber).map { color($0) }
      coverTaglineSize = (arguments?["taglineSize"] as? NSNumber).map { CGFloat($0.doubleValue) } ?? coverTaglineSize
      retryLabel = arguments?["retry"] as? String ?? retryLabel
      result(nil)
    case "readPolicy":
      do {
        result(try readPolicy())
      } catch {
        result(FlutterError(code: "policy_unavailable", message: nil, details: nil))
      }
    case "enableAcceptanceEnrollment":
      // The bundled Dart entrypoint opts in from its compile-time define.
      acceptanceEnrollmentEnabled = true
      result(nil)
    case "enrollmentAvailability":
      guard acceptanceEnrollmentEnabled else {
        result("unavailable")
        return
      }
      var error: NSError?
      if LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
        result("available")
      } else if error?.code == LAError.passcodeNotSet.rawValue {
        result("deviceCredential")
      } else {
        result("unavailable")
      }
    case "claimEnrollmentOffer":
      do {
        guard acceptanceEnrollmentEnabled, active == nil,
              UIApplication.shared.applicationState == .active,
              LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil),
              try readPolicy() == "unenrolled" else {
          result(false)
          return
        }
        try savePolicy("disabled-v2")
        result(try readPolicy() == "disabled-v2")
      } catch {
        result(false)
      }
    case "enroll", "authenticate", "changePolicy":
      guard let id = arguments?["id"] as? Int,
            let reason = arguments?["reason"] as? String, !reason.isEmpty else {
        result(false)
        return
      }
      authorize(call.method, id: id, reason: reason, policy: arguments?["policy"] as? String, result: result)
    case "cancel":
      if let active, active.id == arguments?["id"] as? Int {
        active.cancelReplies.append(result)
        invalidateActive()
      } else {
        result(nil)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  @objc private func concealScene(_ notification: Notification) {
    privacyEpoch += 1
    expectedAttempt = nil
    showRetry?.cancel()
    retryButton?.isHidden = true
    guard privacyAttached, privacyCover == nil,
          let scene = notification.object as? UIWindowScene,
          let window = (scene.delegate as? SceneDelegate)?.window ?? scene.windows.first(where: \.isKeyWindow)
    else { return }

    workspaceView = window.rootViewController?.viewIfLoaded
    workspaceAccessibilityHidden = workspaceView?.accessibilityElementsHidden ?? false
    workspaceView?.accessibilityElementsHidden = true

    let cover = UIView(frame: window.bounds)
    cover.backgroundColor = coverBackground
    cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    cover.accessibilityViewIsModal = true

    let logo = UIImageView(image: coverLogo ?? UIImage(named: "LaunchImage"))
    logo.contentMode = .scaleAspectFit
    logo.isAccessibilityElement = false
    let title = UILabel()
    title.text = coverTitle
    title.textColor = coverForeground
    title.textAlignment = .center
    title.font = editorialCoverFont(size: coverTitleSize, style: .largeTitle)
    title.adjustsFontForContentSizeCategory = true

    let tagline = UILabel()
    tagline.text = coverTagline
    tagline.textColor = coverTaglineColor ?? coverForeground
    tagline.textAlignment = .center
    tagline.numberOfLines = 0
    tagline.font = editorialCoverFont(size: coverTaglineSize, style: .footnote)
    tagline.adjustsFontForContentSizeCategory = true

    let identity = UIStackView(arrangedSubviews: [logo, title, tagline])
    identity.axis = .vertical
    identity.spacing = 24
    identity.setCustomSpacing(8, after: title)
    identity.alignment = .center
    identity.translatesAutoresizingMaskIntoConstraints = false
    cover.addSubview(identity)

    let retry = UIButton(type: .system)
    retry.setTitle(retryLabel, for: .normal)
    retry.setTitleColor(coverForeground, for: .normal)
    retry.titleLabel?.font = .preferredFont(forTextStyle: .body)
    retry.titleLabel?.adjustsFontForContentSizeCategory = true
    retry.isHidden = true
    retry.translatesAutoresizingMaskIntoConstraints = false
    retry.addTarget(self, action: #selector(retryForeground), for: .touchUpInside)
    cover.addSubview(retry)
    NSLayoutConstraint.activate([
      identity.centerXAnchor.constraint(equalTo: cover.centerXAnchor),
      identity.centerYAnchor.constraint(equalTo: cover.centerYAnchor),
      identity.leadingAnchor.constraint(greaterThanOrEqualTo: cover.safeAreaLayoutGuide.leadingAnchor, constant: 24),
      identity.trailingAnchor.constraint(lessThanOrEqualTo: cover.safeAreaLayoutGuide.trailingAnchor, constant: -24),
      tagline.widthAnchor.constraint(lessThanOrEqualTo: identity.widthAnchor),
      logo.widthAnchor.constraint(equalToConstant: 80),
      logo.heightAnchor.constraint(equalToConstant: 80),
      retry.centerXAnchor.constraint(equalTo: cover.safeAreaLayoutGuide.centerXAnchor),
      retry.bottomAnchor.constraint(equalTo: cover.safeAreaLayoutGuide.bottomAnchor, constant: -24),
      retry.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
    ])
    window.addSubview(cover)
    privacyCover = cover
    retryButton = retry
    trace("cover installed")
  }

  private func editorialCoverFont(size: CGFloat, style: UIFont.TextStyle) -> UIFont {
    let font = UIFont(name: "TimesNewRomanPSMT", size: size) ?? .systemFont(ofSize: size)
    return UIFontMetrics(forTextStyle: style).scaledFont(for: font)
  }

  @objc private func sceneBackgrounded(_ notification: Notification) {
    invalidateActive()
    concealScene(notification)
  }

  @objc private func sceneActivated(_ notification: Notification) {
    guard privacyCover?.window?.windowScene === notification.object as? UIWindowScene else { return }
    resumedAt = ProcessInfo.processInfo.systemUptime
    trace("scene activated")
    scheduleRetry()
  }

  private func scheduleRetry() {
    showRetry?.cancel()
    retryButton?.isHidden = true
    let work = DispatchWorkItem { [weak self] in
      guard let self,
            self.privacyCover?.window?.windowScene?.activationState == .foregroundActive else { return }
      self.retryButton?.isHidden = false
    }
    showRetry = work
    // A watchdog only for the recovery action, never a delay before reveal.
    DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
  }

  @objc private func retryForeground() {
    guard privacyCover?.window?.windowScene?.activationState == .foregroundActive else { return }
    scheduleRetry()
    channel?.invokeMethod("retryForeground", arguments: nil)
  }

  @objc private func deviceLocked() {
    deviceLockEpoch += 1
    invalidateActive()
  }

  func presentFrame(epoch: Int?, attempt: Int?, window: UIWindow) {
    guard epoch == privacyEpoch, let attempt, attempt == expectedAttempt,
          let cover = privacyCover, cover.window === window,
          window.windowScene?.activationState == .foregroundActive else { return }
    trace("safe frame accepted")
    cover.removeFromSuperview()
    privacyCover = nil
    showRetry?.cancel()
    retryButton = nil
    expectedAttempt = nil
    workspaceView?.accessibilityElementsHidden = workspaceAccessibilityHidden
    workspaceView = nil
    channel?.invokeMethod("safeFramePresented", arguments: attempt)
  }

  private func color(_ value: NSNumber) -> UIColor {
    let rgb = UInt32(truncatingIfNeeded: value.int64Value)
    return UIColor(
      red: CGFloat((rgb >> 16) & 255) / 255,
      green: CGFloat((rgb >> 8) & 255) / 255,
      blue: CGFloat(rgb & 255) / 255,
      alpha: 1
    )
  }

  private func trace(_ event: String) {
    #if DEBUG
    let now = ProcessInfo.processInfo.systemUptime
    NSLog("ButlerlyAppLock %@ epoch=%d elapsedMs=%.0f sinceResumeMs=%.0f",
          event, privacyEpoch, now * 1000, (now - resumedAt) * 1000)
    #endif
  }

  private func policyDirectory() throws -> URL {
    try FileManager.default.url(
      for: .libraryDirectory, in: .userDomainMask, appropriateFor: nil, create: false
    ).appendingPathComponent("ButlerlyAppLock", isDirectory: true)
  }

  private func readPolicy() throws -> String {
    let url = try policyDirectory().appendingPathComponent("policy")
    do {
      let file = try FileHandle(forReadingFrom: url)
      defer { try? file.close() }
      guard let data = try file.read(upToCount: 33), data.count <= 32,
            (try file.read(upToCount: 1))?.isEmpty != false,
            let wire = String(data: data, encoding: .ascii) else {
        throw CocoaError(.fileReadCorruptFile)
      }
      if wire == "enrolled-v1" { return "enrolled-v2:5:1" }
      if wire == "disabled-v2" || Policy(wire) != nil { return wire }
      throw CocoaError(.fileReadCorruptFile)
    } catch let error as NSError where error.domain == NSCocoaErrorDomain &&
        (error.code == NSFileNoSuchFileError || error.code == NSFileReadNoSuchFileError) {
      return "unenrolled"
    }
  }

  private func savePolicy(_ policy: String) throws {
    var directory = try policyDirectory()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try directory.setResourceValues(values)
    try Data(policy.utf8).write(to: directory.appendingPathComponent("policy"), options: [
      .atomic, .completeFileProtectionUntilFirstUserAuthentication,
    ])
  }

  private func authorize(_ method: String, id: Int, reason: String, policy: String?, result: @escaping FlutterResult) {
    let enroll = method == "enroll"
    guard active == nil, UIApplication.shared.applicationState == .active,
          !enroll || acceptanceEnrollmentEnabled else {
      result(false)
      return
    }
    let current: String
    let requested: String?
    do {
      current = try readPolicy()
      let old = Policy(current)
      guard (old == nil) == enroll else {
        result(false)
        return
      }
      requested = enroll ? "enrolled-v2:5:1" : (method == "changePolicy" ? policy : nil)
      if method == "changePolicy" {
        let next = requested.flatMap(Policy.init)
        guard next != nil || requested == "disabled-v2" else {
          result(false)
          return
        }
        if let next, let old, let requested, next.minutes <= old.minutes,
           !(old.background && !next.background) {
          if requested != current { try savePolicy(requested) }
          result(true)
          return
        }
      }
    } catch {
      result(FlutterError(code: "policy_unavailable", message: nil, details: nil))
      return
    }
    let context = LAContext()
    context.touchIDAuthenticationAllowableReuseDuration = 0
    guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
      result(false)
      return
    }
    let challenge = Challenge(id: id, context: context, reply: result)
    active = challenge
    context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { [weak self, weak challenge] verified, _ in
      DispatchQueue.main.async {
        guard let self, let challenge else { return }
        self.finish(challenge, verified: verified, expected: current, requested: requested)
      }
    }
  }

  @objc private func invalidateActive() {
    guard let active, !active.invalidated else { return }
    active.invalidated = true
    active.context.invalidate()
  }

  private func finish(_ challenge: Challenge, verified: Bool, expected: String, requested: String?) {
    guard active === challenge else { return }
    active = nil
    let accepted = verified && !challenge.invalidated && UIApplication.shared.applicationState != .background
    do {
      if accepted, try readPolicy() == expected {
        if let requested { try savePolicy(requested) }
        challenge.reply(true)
      } else {
        challenge.reply(false)
      }
    } catch {
      challenge.reply(FlutterError(code: "policy_unavailable", message: nil, details: nil))
    }
    for reply in challenge.cancelReplies { reply(nil) }
  }
}
