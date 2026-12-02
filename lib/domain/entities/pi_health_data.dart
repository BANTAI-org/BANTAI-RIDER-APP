class PiHealthData {
  const PiHealthData({
    required this.status,
    required this.dualCameras,
    required this.pipelines,
    required this.recorders,
    required this.rolling,
    this.camerasRunning,
  });

  factory PiHealthData.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final dualCameras = json['dual_cameras'];
    final pipelines = json['pipelines'];
    final recorders = json['recorders'];
    final rolling = json['rolling'];
    final camerasRunning = json['cameras_running'];

    if (status is! String ||
        dualCameras is! bool ||
        pipelines is! int ||
        recorders is! int ||
        rolling is! bool ||
        (camerasRunning != null && camerasRunning is! bool)) {
      throw const FormatException('Invalid Pi health payload');
    }

    return PiHealthData(
      status: status,
      dualCameras: dualCameras,
      pipelines: pipelines,
      recorders: recorders,
      rolling: rolling,
      camerasRunning: camerasRunning,
    );
  }

  final String status;
  final bool dualCameras;
  final int pipelines;
  final int recorders;
  final bool rolling;
  final bool? camerasRunning;
}
