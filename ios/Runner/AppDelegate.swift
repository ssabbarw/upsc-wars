import Compression
import CryptoKit
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // #region agent log
    CursorDebugLog.write(
      hypothesisId: "B",
      location: "AppDelegate.swift:didFinishLaunchingWithOptions",
      message: "App launch",
      data: [
        "bundleId": Bundle.main.bundleIdentifier ?? "",
      ]
    )
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      CursorDebugLog.write(
        hypothesisId: "A",
        location: "AppDelegate.swift:getNotificationSettings",
        message: "UNNotificationSettings snapshot",
        data: [
          "authorizationStatus": "\(settings.authorizationStatus.rawValue)",
          "alertSetting": "\(settings.alertSetting.rawValue)",
          "badgeSetting": "\(settings.badgeSetting.rawValue)",
          "soundSetting": "\(settings.soundSetting.rawValue)"
        ]
      )
    }
    // #endregion
    if let url = launchOptions?[.url] as? URL {
      ShareBridge.handle(url: url)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    ShareBridge.handle(url: url)
    return super.application(app, open: url, options: options)
  }

  override func application(
    _ application: UIApplication,
    continue userActivity: NSUserActivity,
    restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void
  ) -> Bool {
    if userActivity.activityType == NSUserActivityTypeBrowsingWeb,
       let url = userActivity.webpageURL
    {
      ShareBridge.handle(url: url)
    }
    return super.application(
      application,
      continue: userActivity,
      restorationHandler: restorationHandler
    )
  }

  // #region agent log
  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    CursorDebugLog.write(
      hypothesisId: "B",
      location: "AppDelegate.swift:didRegisterForRemoteNotificationsWithDeviceToken",
      message: "APNs registration succeeded",
      data: [
        "deviceTokenBytes": deviceToken.count
      ]
    )
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    CursorDebugLog.write(
      hypothesisId: "B",
      location: "AppDelegate.swift:didFailToRegisterForRemoteNotificationsWithError",
      message: "APNs registration failed",
      data: [
        "error": "\(error)"
      ]
    )
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
  }
  // #endregion

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let registrar = engineBridge.applicationRegistrar
    ShareBridge.register(binaryMessenger: registrar.messenger())
    let assetCopyChannel = FlutterMethodChannel(
      name: "upsc_wars/asset_copy",
      binaryMessenger: registrar.messenger()
    )
    assetCopyChannel.setMethodCallHandler { call, result in
      guard call.method == "copyAssetToFile" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let args = call.arguments as? [String: Any],
            let assetPath = args["assetPath"] as? String,
            let targetPath = args["targetPath"] as? String,
            !assetPath.isEmpty, !targetPath.isEmpty
      else {
        result(FlutterError(code: "INVALID_ARGS", message: "assetPath and targetPath are required", details: nil))
        return
      }
      let lookupKey = FlutterDartProject.lookupKey(forAsset: assetPath)
      guard let sourcePath = Bundle.main.path(forResource: lookupKey, ofType: nil) else {
        result(FlutterError(code: "ASSET_NOT_FOUND", message: "Asset not found: \(assetPath)", details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let fm = FileManager.default
        let targetURL = URL(fileURLWithPath: targetPath)
        let tmpURL = URL(fileURLWithPath: "\(targetPath).tmp")
        do {
          try fm.createDirectory(
            at: targetURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
          )
          if fm.fileExists(atPath: tmpURL.path) {
            try fm.removeItem(at: tmpURL)
          }
          if assetPath.hasSuffix(".enc") {
            try uwqDecryptAndInflate(sourcePath: sourcePath, tmpURL: tmpURL)
          } else {
            try fm.copyItem(at: URL(fileURLWithPath: sourcePath), to: tmpURL)
          }
          if fm.fileExists(atPath: targetURL.path) {
            try fm.removeItem(at: targetURL)
          }
          try fm.moveItem(at: tmpURL, to: targetURL)
          DispatchQueue.main.async { result(nil) }
        } catch {
          try? fm.removeItem(at: tmpURL)
          DispatchQueue.main.async {
            result(FlutterError(code: "COPY_FAILED", message: error.localizedDescription, details: nil))
          }
        }
      }
    }
  }
}

// MARK: - UWQ1 question DB decrypt + inflate (tools/prepare_question_db.py)

private func uwqError(_ message: String) -> NSError {
  NSError(
    domain: "UWQQuestionDb",
    code: -1,
    userInfo: [NSLocalizedDescriptionKey: message]
  )
}

private func uwqReadExactly(_ handle: FileHandle, _ count: Int) throws -> Data {
  var data = Data()
  data.reserveCapacity(count)
  while data.count < count {
    let chunk = handle.readData(ofLength: count - data.count)
    if chunk.isEmpty {
      throw uwqError("Unexpected end of encrypted DB")
    }
    data.append(chunk)
  }
  return data
}

private func uwqDecryptAndInflate(sourcePath: String, tmpURL: URL) throws {
  let fm = FileManager.default
  let compressedURL = URL(fileURLWithPath: tmpURL.path + ".zlib")
  defer { try? fm.removeItem(at: compressedURL) }
  if fm.fileExists(atPath: compressedURL.path) {
    try fm.removeItem(at: compressedURL)
  }
  guard fm.createFile(atPath: compressedURL.path, contents: nil) else {
    throw uwqError("Could not create temp file for encrypted DB")
  }
  let inHandle = try FileHandle(forReadingFrom: URL(fileURLWithPath: sourcePath))
  defer { try? inHandle.close() }
  let outHandle = try FileHandle(forWritingTo: compressedURL)
  defer { try? outHandle.close() }

  let header = try uwqReadExactly(inHandle, 12)
  guard header.subdata(in: 0..<4) == Data("UWQ1".utf8) else {
    throw uwqError("Bad encrypted DB header")
  }
  let baseNonce = header.subdata(in: 4..<12)
  let key = SymmetricKey(data: Data(QuestionDbKey.keyBytes))
  var index: UInt32 = 0
  while true {
    let lenData = inHandle.readData(ofLength: 4)
    if lenData.isEmpty { break }
    guard lenData.count == 4 else {
      throw uwqError("Truncated chunk length in encrypted DB")
    }
    let ctLength = UInt32(bigEndian: lenData.withUnsafeBytes { $0.load(as: UInt32.self) })
    guard ctLength >= 16 else {
      throw uwqError("Invalid chunk length in encrypted DB")
    }
    let cipherText = try uwqReadExactly(inHandle, Int(ctLength))
    var nonceData = Data(baseNonce)
    var indexBE = index.bigEndian
    nonceData.append(Data(bytes: &indexBE, count: 4))
    _ = try AES.GCM.Nonce(data: nonceData)
    let sealed = try AES.GCM.SealedBox(combined: nonceData + cipherText)
    let plain = try AES.GCM.open(sealed, using: key)
    try outHandle.write(contentsOf: plain)
    index += 1
  }
  guard index > 0 else {
    throw uwqError("Encrypted DB contained no chunks")
  }
  try outHandle.synchronize()
  try outHandle.close()
  try uwqInflateZlibFile(sourceURL: compressedURL, outURL: tmpURL)
}

private func uwqInflateZlibFile(sourceURL: URL, outURL: URL) throws {
  let fm = FileManager.default
  if fm.fileExists(atPath: outURL.path) {
    try fm.removeItem(at: outURL)
  }
  guard fm.createFile(atPath: outURL.path, contents: nil) else {
    throw uwqError("Could not create temp file for inflated DB")
  }
  let inHandle = try FileHandle(forReadingFrom: sourceURL)
  defer { try? inHandle.close() }
  let outHandle = try FileHandle(forWritingTo: outURL)
  defer { try? outHandle.close() }

  var stream = compression_stream(
    dst_ptr: UnsafeMutablePointer<UInt8>(bitPattern: 0)!,
    dst_size: 0,
    src_ptr: UnsafePointer<UInt8>(bitPattern: 0)!,
    src_size: 0,
    state: nil
  )
  guard compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB)
    == COMPRESSION_STATUS_OK
  else {
    throw uwqError("Could not init zlib decoder")
  }
  defer { compression_stream_destroy(&stream) }

  let outCapacity = 256 * 1024
  let outBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: outCapacity)
  defer { outBuffer.deallocate() }

  var ended = false
  while !ended {
    let chunk = inHandle.readData(ofLength: 64 * 1024)
    if chunk.isEmpty { break }
    try chunk.withUnsafeBytes { rawBuffer in
      stream.src_ptr = rawBuffer.bindMemory(to: UInt8.self).baseAddress!
      stream.src_size = chunk.count
      while stream.src_size > 0 {
        let srcBefore = stream.src_size
        stream.dst_ptr = outBuffer
        stream.dst_size = outCapacity
        let status = compression_stream_process(&stream, 0)
        let produced = outCapacity - stream.dst_size
        if produced > 0 {
          try outHandle.write(contentsOf: Data(bytes: outBuffer, count: produced))
        }
        if status != COMPRESSION_STATUS_OK && status != COMPRESSION_STATUS_END {
          throw uwqError("zlib inflate failed with status \(status.rawValue)")
        }
        if status == COMPRESSION_STATUS_END {
          ended = true
          break
        }
        if produced == 0 && stream.src_size == srcBefore {
          throw uwqError("zlib inflate made no progress")
        }
      }
    }
  }
  guard ended else {
    throw uwqError("Truncated zlib stream in encrypted DB")
  }
  try outHandle.synchronize()
}

// #region agent log
private enum CursorDebugLog {
  static let sessionId = "3fd9a5"
  static let path = "/Users/sachinsabbarwal/Desktop/upsc_wars_april/upsc_wars/.cursor/debug-3fd9a5.log"

  static func write(
    hypothesisId: String,
    location: String,
    message: String,
    data: [String: Any] = [:],
    runId: String = "pre-fix"
  ) {
    let payload: [String: Any] = [
      "sessionId": sessionId,
      "runId": runId,
      "hypothesisId": hypothesisId,
      "location": location,
      "message": message,
      "data": data,
      "timestamp": Int(Date().timeIntervalSince1970 * 1000)
    ]
    guard let json = try? JSONSerialization.data(withJSONObject: payload),
          var line = String(data: json, encoding: .utf8) else { return }
    line.append("\n")
    guard let bytes = line.data(using: .utf8) else { return }
    do {
      if !FileManager.default.fileExists(atPath: path) {
        FileManager.default.createFile(atPath: path, contents: nil)
      }
      let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
      defer { try? handle.close() }
      try handle.seekToEndOfFile()
      try handle.write(bytes)
    } catch {
      // Never crash due to debug logging.
    }
  }
}
// #endregion
