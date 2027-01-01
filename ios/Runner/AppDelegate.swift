import Flutter
import AVFoundation
import RealtimeKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var voiceBridge: RealtimeKitVoiceBridge?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "bantai/hotspot_settings",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "open" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let url = URL(string: "App-Prefs:root=INTERNET_TETHERING")!
      UIApplication.shared.open(url)
      result(nil)
    }
    let voiceChannel = FlutterMethodChannel(
      name: "bantai/realtimekit_voice",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    let bridge = RealtimeKitVoiceBridge()
    voiceBridge = bridge
    voiceChannel.setMethodCallHandler { call, result in
      bridge.handle(call, result: result)
    }
  }
}

private final class RealtimeKitVoiceBridge: NSObject, RtkMeetingRoomEventListener {
  private var meeting: RealtimeKitClient?
  private var pendingJoinResult: FlutterResult?
  private var pendingLeaveResult: FlutterResult?
  private var joinTimeout: DispatchWorkItem?
  private var isJoined = false
  private var isJoiningRoom = false
  private var isEnding = false

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "requestMicrophonePermission":
      AVAudioSession.sharedInstance().requestRecordPermission { granted in
        DispatchQueue.main.async {
          result(granted)
        }
      }
    case "join":
      guard
        let arguments = call.arguments as? [String: Any],
        let authToken = arguments["authToken"] as? String,
        !authToken.isEmpty
      else {
        result(
          FlutterError(
            code: "VOICE_TOKEN",
            message: "A participant token is required.",
            details: nil
          )
        )
        return
      }
      join(authToken: authToken, result: result)
    case "setMuted":
      guard
        let arguments = call.arguments as? [String: Any],
        let muted = arguments["muted"] as? Bool
      else {
        result(
          FlutterError(
            code: "VOICE_MUTE",
            message: "A mute state is required.",
            details: nil
          )
        )
        return
      }
      setMuted(muted, result: result)
    case "leave":
      leave(result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func join(authToken: String, result: @escaping FlutterResult) {
    guard meeting == nil else {
      result(
        FlutterError(
          code: "VOICE_ACTIVE",
          message: "A voice session is already active.",
          details: nil
        )
      )
      return
    }

    let client = RealtimeKitiOSClientBuilder().build()
    meeting = client
    pendingJoinResult = result
    isJoined = false
    isEnding = false
    client.addMeetingRoomEventListener(meetingRoomEventListener: self)

    let timeout = DispatchWorkItem { [weak self] in
      self?.finishJoin(error: "The voice session did not finish joining.")
    }
    joinTimeout = timeout
    DispatchQueue.main.asyncAfter(deadline: .now() + 45, execute: timeout)

    let meetingInfo = RtkMeetingInfo(
      authToken: authToken,
      enableAudio: true,
      enableVideo: false
    )
    client.doInit(
      meetingInfo: meetingInfo,
      onSuccess: { [weak self] in
        guard let self, self.meeting === client, !self.isEnding else { return }
        self.isJoiningRoom = true
        client.joinRoom(
          onSuccess: {
            guard self.meeting === client else { return }
            self.isJoiningRoom = false
            if self.isEnding {
              self.finishDeferredLeave(client, joined: true)
              return
            }
            self.isJoined = true
            self.finishJoin()
          },
          onFailure: { error in
            guard self.meeting === client else { return }
            self.isJoiningRoom = false
            if self.isEnding {
              self.finishDeferredLeave(client, joined: false)
              return
            }
            self.finishJoin(error: String(describing: error))
          }
        )
      },
      onFailure: { [weak self] error in
        guard let self, self.meeting === client else { return }
        self.finishJoin(error: String(describing: error))
      }
    )
  }

  func onMeetingRoomJoinCompleted(meeting: RealtimeKitClient) {
    guard meeting === self.meeting else { return }
    if isEnding {
      isJoiningRoom = false
      finishDeferredLeave(meeting, joined: true)
      return
    }
    isJoined = true
    finishJoin()
  }

  func onMeetingRoomJoinFailed(error: MeetingError) {
    if isEnding, let meeting {
      isJoiningRoom = false
      finishDeferredLeave(meeting, joined: false)
      return
    }
    finishJoin(error: String(describing: error))
  }

  func onActiveTabUpdate(
    meeting: RealtimeKitClient,
    activeTab: ActiveTab
  ) {}

  func onMeetingEnded() {}

  func onMeetingInitCompleted(meeting: RealtimeKitClient) {}

  func onMeetingInitFailed(error: MeetingError) {
    finishJoin(error: String(describing: error))
  }

  func onMeetingInitStarted() {}

  func onMeetingRoomJoinStarted() {}

  func onMeetingRoomLeaveCompleted() {}

  func onMeetingRoomLeaveStarted() {}

  func onMediaConnectionUpdate(update: MediaConnectionUpdate) {}

  func onSocketConnectionUpdate(newState: SocketConnectionState) {}

  private func finishJoin(error: String? = nil) {
    let result = pendingJoinResult
    pendingJoinResult = nil
    joinTimeout?.cancel()
    joinTimeout = nil
    guard let result else { return }

    if let error {
      isEnding = true
      let failedMeeting = meeting
      failedMeeting?.removeMeetingRoomEventListener(meetingRoomEventListener: self)
      meeting = nil
      isJoined = false
      isJoiningRoom = false
      let flutterError = FlutterError(
        code: "VOICE_JOIN",
        message: error,
        details: nil
      )
      let completeWithJoinError = {
        DispatchQueue.main.async {
          result(flutterError)
        }
      }
      failedMeeting?.release(
        onSuccess: completeWithJoinError,
        onFailure: { releaseError in
          NSLog("Could not release RealtimeKit after a failed join: %@", releaseError.description)
          completeWithJoinError()
        }
      )
      if failedMeeting == nil {
        completeWithJoinError()
      }
    } else {
      DispatchQueue.main.async {
        result(["joined": true])
      }
    }
  }

  private func setMuted(_ muted: Bool, result: @escaping FlutterResult) {
    guard let meeting, isJoined else {
      result(
        FlutterError(
          code: "VOICE_INACTIVE",
          message: "Join a voice session first.",
          details: nil
        )
      )
      return
    }

    if muted {
      meeting.localUser.disableAudio { error in
        self.finishMute(
          muted,
          error: error.map { String(describing: $0) },
          result: result
        )
      }
    } else {
      meeting.localUser.enableAudio { error in
        self.finishMute(
          muted,
          error: error.map { String(describing: $0) },
          result: result
        )
      }
    }
  }

  private func finishMute(
    _ muted: Bool,
    error: String?,
    result: @escaping FlutterResult
  ) {
    DispatchQueue.main.async {
      if let error {
        result(
          FlutterError(
            code: "VOICE_AUDIO",
            message: error,
            details: nil
          )
        )
      } else {
        result(["muted": muted])
      }
    }
  }

  private func leave(result: @escaping FlutterResult) {
    joinTimeout?.cancel()
    joinTimeout = nil
    isEnding = true
    guard let meeting else {
      pendingJoinResult = nil
      result(nil)
      return
    }

    if let pendingJoinResult {
      pendingJoinResult(
        FlutterError(
          code: "VOICE_JOIN_CANCELLED",
          message: "The voice session was closed before joining completed.",
          details: nil
        )
      )
      self.pendingJoinResult = nil
    }

    if isJoiningRoom {
      pendingLeaveResult = result
      let timeout = DispatchWorkItem { [weak self] in
        self?.finishDeferredLeave(meeting, joined: self?.isJoined ?? false)
      }
      joinTimeout = timeout
      DispatchQueue.main.asyncAfter(deadline: .now() + 45, execute: timeout)
      return
    }

    meeting.removeMeetingRoomEventListener(meetingRoomEventListener: self)
    if isJoined {
      meeting.leaveRoom(
        onSuccess: {
          self.releaseAfterLeave(meeting, result: result)
        },
        onFailure: { error in
          NSLog(
            "RealtimeKit leaveRoom failed; releasing the voice session anyway: %@",
            String(describing: error)
          )
          self.releaseAfterLeave(meeting, result: result)
        }
      )
    } else {
      releaseAfterLeave(meeting, result: result)
    }
  }

  private func finishDeferredLeave(_ meeting: RealtimeKitClient, joined: Bool) {
    guard let result = pendingLeaveResult, self.meeting === meeting else { return }
    pendingLeaveResult = nil
    joinTimeout?.cancel()
    joinTimeout = nil
    isJoiningRoom = false
    isJoined = joined
    meeting.removeMeetingRoomEventListener(meetingRoomEventListener: self)

    if joined {
      meeting.leaveRoom(
        onSuccess: {
          self.releaseAfterLeave(meeting, result: result)
        },
        onFailure: { error in
          NSLog(
            "RealtimeKit leaveRoom failed; releasing the voice session anyway: %@",
            String(describing: error)
          )
          self.releaseAfterLeave(meeting, result: result)
        }
      )
    } else {
      releaseAfterLeave(meeting, result: result)
    }
  }

  private func releaseAfterLeave(
    _ meeting: RealtimeKitClient,
    result: @escaping FlutterResult,
    error: String? = nil
  ) {
    meeting.release(
      onSuccess: {
        self.finishLeave(meeting, result: result, error: error)
      },
      onFailure: { releaseError in
        let releaseMessage = String(describing: releaseError)
        if releaseMessage.contains("1006") {
          NSLog(
            "RealtimeKit release reported WebSocket closure 1006 after leaving: %@",
            releaseMessage
          )
          self.finishLeave(meeting, result: result, error: error)
        } else {
          self.finishLeave(
            meeting,
            result: result,
            error: error ?? releaseMessage
          )
        }
      }
    )
  }

  private func finishLeave(
    _ meeting: RealtimeKitClient,
    result: @escaping FlutterResult,
    error: String?
  ) {
    if self.meeting === meeting {
      self.meeting = nil
      isJoined = false
    }
    DispatchQueue.main.async {
      if let error {
        result(
          FlutterError(
            code: "VOICE_LEAVE",
            message: error,
            details: nil
          )
        )
      } else {
        result(nil)
      }
    }
  }
}
