import AVFoundation
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self
    }
    application.registerForRemoteNotifications()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "VideoEditorChannel") {
      let channel = FlutterMethodChannel(
        name: "com.polzet_app/video_editor",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        if call.method == "extractVideoThumbnail" {
          guard
            let args = call.arguments as? [String: Any],
            let inputPath = args["inputPath"] as? String
          else {
            result(FlutterError(code: "INVALID_ARGUMENTS", message: "inputPath is required", details: nil))
            return
          }
          self?.extractVideoThumbnail(inputPath: inputPath, result: result)
          return
        }

        guard call.method == "rotateVideo" || call.method == "processVideo" else {
          result(FlutterMethodNotImplemented)
          return
        }
        guard
          let args = call.arguments as? [String: Any],
          let inputPath = args["inputPath"] as? String,
          let outputPath = args["outputPath"] as? String
        else {
          result(FlutterError(code: "INVALID_ARGUMENTS", message: "inputPath and outputPath are required", details: nil))
          return
        }
        let degrees = args["degrees"] as? Int ?? 0
        let aspectRatio = (args["aspectRatio"] as? NSNumber)?.doubleValue
        let rawMatrix = args["colorMatrix"] as? [NSNumber]
        let colorMatrix = rawMatrix?.map { $0.doubleValue }
        self?.processVideoFile(
          inputPath: inputPath,
          outputPath: outputPath,
          degrees: degrees,
          targetAspectRatio: aspectRatio,
          colorMatrix: colorMatrix,
          result: result
        )
      }
    }
  }

  private func extractVideoThumbnail(inputPath: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let asset = AVURLAsset(url: URL(fileURLWithPath: inputPath))
      let generator = AVAssetImageGenerator(asset: asset)
      generator.appliesPreferredTrackTransform = true
      generator.maximumSize = CGSize(width: 220, height: 220)
      do {
        let cgImage = try generator.copyCGImage(at: .zero, actualTime: nil)
        let data = UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.8)
        DispatchQueue.main.async {
          if let data = data {
            result(FlutterStandardTypedData(bytes: data))
          } else {
            result(nil)
          }
        }
      } catch {
        DispatchQueue.main.async {
          result(nil)
        }
      }
    }
  }

  private func processVideoFile(
    inputPath: String,
    outputPath: String,
    degrees: Int,
    targetAspectRatio: Double?,
    colorMatrix: [Double]?,
    result: @escaping FlutterResult
  ) {
    let inputURL = URL(fileURLWithPath: inputPath)
    let outputURL = URL(fileURLWithPath: outputPath)
    try? FileManager.default.removeItem(at: outputURL)

    let asset = AVURLAsset(url: inputURL)
    guard let videoTrack = asset.tracks(withMediaType: .video).first else {
      result(FlutterError(code: "NO_VIDEO_TRACK", message: "No video track found", details: nil))
      return
    }

    let composition = AVMutableComposition()
    guard let compVideoTrack = composition.addMutableTrack(
      withMediaType: .video,
      preferredTrackID: kCMPersistentTrackID_Invalid
    ) else {
      result(FlutterError(code: "TRACK_ERROR", message: "Failed to create video track", details: nil))
      return
    }

    let timeRange = CMTimeRange(start: .zero, duration: asset.duration)
    do {
      try compVideoTrack.insertTimeRange(timeRange, of: videoTrack, at: .zero)
      if let audioTrack = asset.tracks(withMediaType: .audio).first,
         let compAudioTrack = composition.addMutableTrack(
           withMediaType: .audio,
           preferredTrackID: kCMPersistentTrackID_Invalid
         ) {
        try compAudioTrack.insertTimeRange(timeRange, of: audioTrack, at: .zero)
      }
    } catch {
      result(FlutterError(code: "COMPOSITION_ERROR", message: error.localizedDescription, details: nil))
      return
    }

    let radians = CGFloat(degrees) * .pi / 180.0
    let combinedTransform = videoTrack.preferredTransform.concatenating(CGAffineTransform(rotationAngle: radians))
    let transformedRect = CGRect(origin: .zero, size: videoTrack.naturalSize).applying(combinedTransform)
    let uprightTransform = combinedTransform.concatenating(
      CGAffineTransform(translationX: -transformedRect.origin.x, y: -transformedRect.origin.y)
    )

    let srcW = abs(transformedRect.width)
    let srcH = abs(transformedRect.height)
    var finalTransform = uprightTransform
    var renderW = srcW
    var renderH = srcH

    if let aspect = targetAspectRatio, aspect > 0, srcW > 0, srcH > 0 {
      let ratio = CGFloat(aspect)
      if srcW / srcH > ratio {
        renderW = floor(srcH * ratio)
        renderH = floor(srcH)
      } else {
        renderW = floor(srcW)
        renderH = floor(srcW / ratio)
      }
      renderW = max(2, CGFloat(Int(renderW) & ~1))
      renderH = max(2, CGFloat(Int(renderH) & ~1))
      let offsetX = (renderW - srcW) / 2.0
      let offsetY = (renderH - srcH) / 2.0
      finalTransform = uprightTransform.concatenating(
        CGAffineTransform(translationX: offsetX, y: offsetY)
      )
    }

    let renderSize = CGSize(width: max(2, renderW), height: max(2, renderH))

    let videoComposition: AVMutableVideoComposition
    if let matrix = colorMatrix, matrix.count == 20 {
      compVideoTrack.preferredTransform = combinedTransform
      videoComposition = AVMutableVideoComposition(asset: composition) { request in
        var image = request.sourceImage.clampedToExtent()
        let extent = request.sourceImage.extent
        if abs(renderW - extent.width) > 1 || abs(renderH - extent.height) > 1 {
          let cropRect = CGRect(
            x: extent.origin.x + (extent.width - renderW) / 2.0,
            y: extent.origin.y + (extent.height - renderH) / 2.0,
            width: renderW,
            height: renderH
          )
          image = image.cropped(to: cropRect).transformed(
            by: CGAffineTransform(translationX: -cropRect.origin.x, y: -cropRect.origin.y)
          )
        }
        if let ciFilter = CIFilter(name: "CIColorMatrix") {
          ciFilter.setValue(image, forKey: kCIInputImageKey)
          ciFilter.setValue(CIVector(x: matrix[0], y: matrix[1], z: matrix[2], w: matrix[3]), forKey: "inputRVector")
          ciFilter.setValue(CIVector(x: matrix[5], y: matrix[6], z: matrix[7], w: matrix[8]), forKey: "inputGVector")
          ciFilter.setValue(CIVector(x: matrix[10], y: matrix[11], z: matrix[12], w: matrix[13]), forKey: "inputBVector")
          ciFilter.setValue(CIVector(x: matrix[15], y: matrix[16], z: matrix[17], w: matrix[18]), forKey: "inputAVector")
          ciFilter.setValue(
            CIVector(x: matrix[4] / 255.0, y: matrix[9] / 255.0, z: matrix[14] / 255.0, w: matrix[19] / 255.0),
            forKey: "inputBiasVector"
          )
          if let outputImage = ciFilter.outputImage {
            image = outputImage
          }
        }
        let targetRect = CGRect(origin: .zero, size: renderSize)
        request.finish(with: image.cropped(to: targetRect), context: nil)
      }
      videoComposition.renderSize = renderSize
    } else {
      let instruction = AVMutableVideoCompositionInstruction()
      instruction.timeRange = timeRange
      let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compVideoTrack)
      layerInstruction.setTransform(finalTransform, at: .zero)
      instruction.layerInstructions = [layerInstruction]

      videoComposition = AVMutableVideoComposition()
      videoComposition.instructions = [instruction]
      videoComposition.renderSize = renderSize
      videoComposition.frameDuration = CMTime(value: 1, timescale: 30)
    }

    guard let exportSession = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
      result(FlutterError(code: "EXPORT_ERROR", message: "Failed to create export session", details: nil))
      return
    }
    exportSession.outputURL = outputURL
    exportSession.outputFileType = .mp4
    exportSession.videoComposition = videoComposition
    exportSession.shouldOptimizeForNetworkUse = true

    exportSession.exportAsynchronously {
      DispatchQueue.main.async {
        if exportSession.status == .completed {
          result(outputPath)
        } else {
          result(FlutterError(
            code: "EXPORT_FAILED",
            message: exportSession.error?.localizedDescription ?? "Failed to export edited video",
            details: nil
          ))
        }
      }
    }
  }

  @available(iOS 10.0, *)
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    let userInfo = notification.request.content.userInfo
    if isFlutterLocalNotification(userInfo) {
      completionHandler(localPresentationOptions(from: userInfo))
      return
    }
    super.userNotificationCenter(
      center,
      willPresent: notification,
      withCompletionHandler: completionHandler
    )
  }

  private func isFlutterLocalNotification(_ userInfo: [AnyHashable: Any]) -> Bool {
    return userInfo["gcm.message_id"] == nil
      && userInfo["NotificationId"] != nil
      && userInfo["presentAlert"] != nil
      && userInfo["presentSound"] != nil
      && userInfo["presentBadge"] != nil
      && userInfo["payload"] != nil
  }

  @available(iOS 10.0, *)
  private func localPresentationOptions(
    from userInfo: [AnyHashable: Any]
  ) -> UNNotificationPresentationOptions {
    var options: UNNotificationPresentationOptions = []
    if #available(iOS 14.0, *) {
      if (userInfo["presentBanner"] as? NSNumber)?.boolValue == true {
        options.insert(.banner)
      }
      if (userInfo["presentList"] as? NSNumber)?.boolValue == true {
        options.insert(.list)
      }
    } else if (userInfo["presentAlert"] as? NSNumber)?.boolValue == true {
      options.insert(.alert)
    }
    if (userInfo["presentSound"] as? NSNumber)?.boolValue == true {
      options.insert(.sound)
    }
    if (userInfo["presentBadge"] as? NSNumber)?.boolValue == true {
      options.insert(.badge)
    }
    return options
  }
}
